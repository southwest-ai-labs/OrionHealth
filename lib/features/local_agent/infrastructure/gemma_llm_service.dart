import 'package:injectable/injectable.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/citation_gate.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/hai_def_consent_gate.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/local_model_policy.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/red_flag_router.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/vector_store_service.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/llm_adapter.dart';
import 'package:orionhealth_health/features/local_agent/infrastructure/llm_service.dart';
import 'package:orionhealth_health/features/settings/domain/services/device_capability_service.dart';
import 'package:orionhealth_health/features/user_profile/domain/repositories/user_profile_repository.dart';

/// Gemma-powered streaming LLM service for strictly local on-device inference.
///
/// Implements ADR-ORION-002 and ADR-ORION-003:
/// - L0 deterministic red-flag short-circuit before any LLM invocation
/// - 100% local on-device path (Gemma local / MedGemma opt-in / Ollama localhost)
/// - ZERO cloud fallback for PHI (`allowCloud` is never used to transmit PHI)
/// - Fail-closed HAI-DEF consent gate and RAM tier check before executing MedGemma
/// - Fail-closed CitationGate verification on numeric claims
/// - Full offline extractive fallback when local LLM is unavailable, ineligible, or ungrounded
@LazySingleton(as: LlmService)
class GemmaLlmService implements LlmService {
  final VectorStoreService _vectorStoreService;
  final UserProfileRepository _userProfileRepository;
  final LlmAdapter _llmAdapter;
  final HaiDefConsentGate? _haiDefConsentGate;
  final DeviceCapabilityService? _deviceCapabilityService;

  GemmaLlmService(
    this._vectorStoreService,
    this._userProfileRepository,
    @Named('gemma') this._llmAdapter, {
    HaiDefConsentGate? haiDefConsentGate,
    DeviceCapabilityService? deviceCapabilityService,
  })  : _haiDefConsentGate = haiDefConsentGate,
        _deviceCapabilityService = deviceCapabilityService;

  @override
  Stream<String> generate(String prompt) async* {
    // 0. ADR-ORION-002 L0 deterministic red-flag short-circuit (zero LLM)
    final redFlag = evaluateRedFlags(prompt);
    if (redFlag.triggered) {
      yield redFlag.guidance;
      return;
    }

    // Keep profile read for future local-only aiOptIn preference; NEVER send PHI to cloud.
    await _userProfileRepository.getUserProfile();

    // 1. Retrieve RAG context from local vector store
    final contextDocs = await _vectorStoreService.search(prompt);

    String contextText = "";
    if (contextDocs.isNotEmpty) {
      contextText = "\n\nContexto relevante de mi memoria médica:\n${contextDocs.map((d) => "- $d").join("\n")}";
    }

    // 2. Bounded safety system prompt (ADR-ORION-002: no clinical diagnosis, no ungrounded numbers)
    const systemPrompt = """
Eres OrionHealth, un asistente local de organización de evidencia y preparación de consulta médica.
Operas 100% en el dispositivo para proteger la privacidad del usuario.

REGLAS ESTRICTAS (ADR-ORION-002):
1. NO eres un motor clínico ni emites diagnósticos, prescripciones ni cadenas especulativas.
2. USA ÚNICAMENTE las cifras, dosis, unidades y datos presentes literalmente en el 'CONTEXTO LOCAL' provisto. No inventes ni extrapoles números.
3. BANDERAS ROJAS: si el usuario describe síntomas de urgencia (dolor torácico, dificultad respiratoria grave, pérdida de conciencia, convulsiones, sangrado severo o riesgo de autolesión), indica derivación inmediata a urgencias sin especular.
4. ANTI-NOCEBO: evita lenguaje alarmista; resume hechos del historial y formula 2-3 preguntas concretas para el profesional de salud.
5. IDIOMA: responde en español claro y conciso, y recuerda siempre consultar a un profesional de salud habilitado.
""";

    // 3. Build the augmented prompt
    final augmentedPrompt = """
$systemPrompt

LOCAL MEDICAL CONTEXT (RAG):
$contextText

USER QUERY:
$prompt

Response (Spanish):
""";

    // 4. Stream via local-only adapter (ADR-ORION-002 + ADR-ORION-003 fail-closed gates)
    try {
      final available = await _llmAdapter.isAvailable();

      if (available) {
        final activeDescriptor =
            LocalModelPolicy.lookupById(_readActiveModelName());
        if (activeDescriptor != null) {
          // ADR-ORION-003: fail-closed HAI-DEF consent check
          if (activeDescriptor.requiresTermsAcceptance) {
            final consentGate = _haiDefConsentGate;
            final accepted = consentGate != null &&
                await consentGate.isAccepted(modelId: activeDescriptor.id);
            if (!accepted) {
              yield* _offlineFallback(prompt, contextDocs);
              return;
            }
          }

          // ADR-ORION-003: fail-closed RAM tier check when device capability is wired
          final capabilityService = _deviceCapabilityService;
          if (capabilityService != null) {
            final capability = await capabilityService.detectCapability();
            if (!LocalModelPolicy.isCompatible(
              activeDescriptor,
              capability.totalMemoryMb,
            )) {
              yield* _offlineFallback(prompt, contextDocs);
              return;
            }
          }
        }

        final response = await _llmAdapter.generate(augmentedPrompt);
        final citationCheck = verifyCitations(response, contextDocs);
        if (!citationCheck.ok) {
          // Fail-closed: never stream ungrounded numeric claims from the LLM
          yield* _offlineFallback(prompt, contextDocs);
          return;
        }

        for (var i = 0; i < response.length; i++) {
          yield response[i];
          if (i % 4 == 0) {
            await Future.delayed(const Duration(milliseconds: 10));
          }
        }
      } else {
        // Full offline extractive fallback — never transmit PHI to cloud
        yield* _offlineFallback(prompt, contextDocs);
      }
    } catch (e) {
      // Fallback en error (incluye OOM o fallo de sesión LiteRT-LM): responder con info local
      yield* _offlineFallback(prompt, contextDocs);
    }
  }

  String? _readActiveModelName() {
    try {
      return _llmAdapter.modelName;
    } catch (_) {
      return null;
    }
  }

  /// Fallback puramente offline usando solo el contexto local
  Stream<String> _offlineFallback(String prompt, List<String> contextDocs) async* {
    final intro = "🤖 OrionHealth (modo offline)\n\n";
    for (var i = 0; i < intro.length; i++) {
      yield intro[i];
      await Future.delayed(const Duration(milliseconds: 15));
    }

    if (contextDocs.isNotEmpty) {
      final msg = "Basado en mi conocimiento médico local, esto es lo relevante a tu consulta:\n\n";
      for (var i = 0; i < msg.length; i++) {
        yield msg[i];
        await Future.delayed(const Duration(milliseconds: 10));
      }

      for (final doc in contextDocs) {
        for (var i = 0; i < doc.length; i++) {
          yield doc[i];
          await Future.delayed(const Duration(milliseconds: 5));
        }
        yield '\n';
      }

      final footer = "\n⚠️ Esta información es solo referencial. Consulta a tu médico para un diagnóstico profesional.";
      for (var i = 0; i < footer.length; i++) {
        yield footer[i];
        await Future.delayed(const Duration(milliseconds: 8));
      }
    } else {
      final noContext = "No tengo información médica local relevante para tu consulta.\n\n"
          "Recomendación: Agrega registros médicos a OrionHealth para que pueda ayudarte mejor.\n"
          "Mientras tanto, consulta a tu médico de confianza.";
      for (var i = 0; i < noContext.length; i++) {
        yield noContext[i];
        await Future.delayed(const Duration(milliseconds: 10));
      }
    }
  }
}
