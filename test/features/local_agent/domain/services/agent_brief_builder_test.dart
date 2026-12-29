import 'package:flutter_test/flutter_test.dart';
import 'package:health_contract/health_contract.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/agent_brief_builder.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/nutrition_energy_engine.dart';

MealLog _makeMeal({
  required String consumedAt,
  required String mealType,
  required int calories,
  required double proteinG,
}) {
  return MealLog(
    consumedAt: consumedAt,
    mealType: mealType,
    items: const [MealItem(ref: 'gos:ingredient:grains/avena', grams: 50)],
    nutrition: Nutrition(
      calories: calories,
      proteinG: proteinG,
      fatG: 5,
      carbsG: 40,
      fiberG: 4,
      sugarG: 3,
      micros: const {},
    ),
    nutritionSource: 'computed',
    origin: const MealOrigin(app: 'orionhealth'),
  );
}

void main() {
  final localhostEndpoint = Uri(
    scheme: 'http',
    host: 'localhost',
    port: 11434,
    path: '/api/generate',
  ).toString();
  final ipv4LoopbackEndpoint = Uri(
    scheme: 'http',
    host: '127.0.0.1',
    port: 8080,
    path: '/v1/chat',
  ).toString();
  final ipv6LoopbackEndpoint = Uri(
    scheme: 'http',
    host: '::1',
    port: 11434,
  ).toString();
  final remoteEndpoint = Uri(
    scheme: 'https',
    host: '198.51.100.10',
    path: '/v1/chat',
  ).toString();
  final ftpLoopbackEndpoint = Uri(
    scheme: 'ftp',
    host: 'localhost',
    port: 21,
  ).toString();

  group('agent_brief_builder', () {
    test('isLocalOnlyEndpoint allows loopback hosts and blocks remote hosts', () {
      expect(isLocalOnlyEndpoint(localhostEndpoint), isTrue);
      expect(isLocalOnlyEndpoint(ipv4LoopbackEndpoint), isTrue);
      expect(isLocalOnlyEndpoint(ipv6LoopbackEndpoint), isTrue);
      expect(isLocalOnlyEndpoint(remoteEndpoint), isFalse);
      expect(isLocalOnlyEndpoint(ftpLoopbackEndpoint), isFalse);
    });

    test('builds deterministic L0 brief with allergen-safe GOS suggestions and defaults aiOptIn=false', () async {
      final report = evaluateDailyNutritionEnergy(
        DailyNutritionEnergyInput(
          date: '2026-12-28',
          profile: const MetabolicProfile(
            weightKg: 75,
            heightCm: 175,
            ageYears: 32,
            sex: BiologicalSex.male,
            activityLevel: ActivityLevel.moderate,
          ),
          meals: [
            _makeMeal(
              consumedAt: '2026-12-28T08:00:00Z',
              mealType: 'breakfast',
              calories: 250,
              proteinG: 8,
            ),
          ],
          allergens: const ['maní', 'pescado', 'camarón'],
        ),
      );

      final brief = buildDailyAgentBrief(report);
      expect(brief.mode, AgentBriefMode.l0Deterministic);
      expect(brief.redFlagShortCircuit, isFalse);
      expect(brief.mealSuggestions, isNotEmpty);
      expect(
        brief.mealSuggestions.any(
          (s) =>
              s.gosRef == 'legumes/mani' ||
              s.gosRef == 'proteins/pescado' ||
              s.gosRef == 'proteins/camaron',
        ),
        isFalse,
      );

      var called = false;
      final outcome = await runSafeCapa2Synthesis(
        brief: brief,
        policy: kDefaultAgentPolicy,
        synthesizer: (_) async {
          called = true;
          return 'should not run';
        },
      );

      expect(called, isFalse);
      expect(outcome.status, Capa2SynthesisStatus.disabledL0Only);
    });

    test('short-circuits red flags and blocks Capa 2 even with aiOptIn=true', () async {
      final report = evaluateDailyNutritionEnergy(
        DailyNutritionEnergyInput(
          date: '2026-12-28',
          profile: const MetabolicProfile(
            weightKg: 75,
            heightCm: 175,
            ageYears: 32,
            sex: BiologicalSex.male,
            activityLevel: ActivityLevel.light,
          ),
          mealNotes: const ['Hoy siento dolor de pecho al caminar'],
        ),
      );

      final brief = buildDailyAgentBrief(report);
      expect(brief.mode, AgentBriefMode.l0RedFlagShortCircuit);
      expect(brief.redFlagShortCircuit, isTrue);
      expect(brief.mealSuggestions, isEmpty);
      expect(brief.localPromptPayload, isNull);

      final outcome = await runSafeCapa2Synthesis(
        brief: brief,
        policy: AgentExecutionPolicy(
          aiOptIn: true,
          provider: LocalLlmProvider.ollamaLocalhost,
          localEndpointUrl: localhostEndpoint,
        ),
        synthesizer: (_) async => 'blocked',
      );
      expect(outcome.status, Capa2SynthesisStatus.blockedRedFlag);
    });

    test('suppresses protein suggestions on CKD and strips PHI from ZeroPhiDietaryContext', () {
      final report = evaluateDailyNutritionEnergy(
        DailyNutritionEnergyInput(
          date: '2026-12-28',
          profile: const MetabolicProfile(
            weightKg: 70,
            heightCm: 170,
            ageYears: 55,
            sex: BiologicalSex.female,
            activityLevel: ActivityLevel.light,
          ),
          conditions: const [
            ClinicalConditionInput(
              name: 'Enfermedad renal crónica estadio 3',
              icd10: 'N18.3',
            ),
          ],
          allergens: const ['huevo'],
        ),
      );

      final brief = buildDailyAgentBrief(report);
      expect(brief.mealSuggestions, isEmpty);
      expect(brief.zeroPhiDietaryContext.requiresClinicalSupervision, isTrue);

      final serialized = brief.zeroPhiDietaryContext.toJson().toString();
      expect(serialized.contains('N18.3'), isFalse);
      expect(serialized.toLowerCase().contains('renal'), isFalse);
    });

    test('blocks remote endpoints and enforces fail-closed CitationGate on Capa 2', () async {
      final report = evaluateDailyNutritionEnergy(
        DailyNutritionEnergyInput(
          date: '2026-12-28',
          profile: const MetabolicProfile(
            weightKg: 75,
            heightCm: 175,
            ageYears: 32,
            sex: BiologicalSex.male,
            activityLevel: ActivityLevel.moderate,
          ),
          meals: [
            _makeMeal(
              consumedAt: '2026-12-28T08:00:00Z',
              mealType: 'breakfast',
              calories: 250,
              proteinG: 8,
            ),
          ],
        ),
      );

      final brief = buildDailyAgentBrief(report);

      final remoteOutcome = await runSafeCapa2Synthesis(
        brief: brief,
        policy: AgentExecutionPolicy(
          aiOptIn: true,
          provider: LocalLlmProvider.ollamaLocalhost,
          localEndpointUrl: remoteEndpoint,
        ),
        synthesizer: (_) async => 'should not run',
      );
      expect(remoteOutcome.status, Capa2SynthesisStatus.blockedNonLocalEndpoint);

      final hallucinatedOutcome = await runSafeCapa2Synthesis(
        brief: brief,
        policy: AgentExecutionPolicy(
          aiOptIn: true,
          provider: LocalLlmProvider.ollamaLocalhost,
          localEndpointUrl: localhostEndpoint,
        ),
        synthesizer: (_) async => 'Consume 999 kcal extras hoy.',
      );
      expect(hallucinatedOutcome.status, Capa2SynthesisStatus.blockedCitationGate);
      expect(hallucinatedOutcome.gate?.ungrounded, contains('999 kcal'));

      final verifiedOutcome = await runSafeCapa2Synthesis(
        brief: brief,
        policy: const AgentExecutionPolicy(
          aiOptIn: true,
          provider: LocalLlmProvider.onDeviceGemma,
        ),
        synthesizer: (_) async =>
            'Hoy registraste 250 kcal y 8 g de proteína en el desayuno.',
      );
      expect(verifiedOutcome.status, Capa2SynthesisStatus.verifiedL2);
      expect(verifiedOutcome.gate?.ok, isTrue);
    });
  });
}
