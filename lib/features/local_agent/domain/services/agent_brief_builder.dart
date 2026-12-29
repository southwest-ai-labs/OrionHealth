import 'package:orionhealth_health/features/local_agent/domain/services/citation_gate.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/gos_base_basket.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/nutrition_energy_engine.dart';

/// ADR-ORION-002 Capa 1 -> Capa 2 Local-First Agent Brief Builder & Fail-Closed Bridge
/// (Flutter / Dart parity with `OrionHealth/src-astro/src/lib/agent/agentBriefBuilder.ts`).
enum LocalLlmProvider { none, ollamaLocalhost, onDeviceGemma, xavierLocal }

class AgentExecutionPolicy {
  const AgentExecutionPolicy({
    this.aiOptIn = false,
    this.provider = LocalLlmProvider.none,
    this.localEndpointUrl,
  });

  /// ADR-ORION-002: false by default. Capa 2 never runs unless explicitly opted in.
  final bool aiOptIn;
  final LocalLlmProvider provider;

  /// Optional HTTP endpoint for local Ollama / Xavier bridge. Must be loopback-only.
  final String? localEndpointUrl;
}

const AgentExecutionPolicy kDefaultAgentPolicy = AgentExecutionPolicy();

enum BriefCardSeverity { info, warning, clinicalCaution, redFlag }

class AgentBriefCard {
  AgentBriefCard({
    required this.id,
    required this.title,
    required this.severity,
    required List<String> bullets,
  }) : bullets = List.unmodifiable(bullets);

  final String id;
  final String title;
  final BriefCardSeverity severity;
  final List<String> bullets;
}

class BasketProteinSuggestion {
  const BasketProteinSuggestion({
    required this.gosRef,
    required this.name,
    required this.suggestedGrams,
    required this.calories,
    required this.proteinG,
    required this.fdcId,
    required this.sourceUrl,
    required this.rationale,
  });

  final String gosRef;
  final String name;
  final int suggestedGrams;
  final int calories;
  final double proteinG;
  final String fdcId;
  final String sourceUrl;
  final String rationale;
}

/// Zero-PHI summary safe to share with non-clinical meal planners (GOS / BioHuman / Xavier
/// non-vault tools). Never includes diagnoses, ICD-10 codes, medications, vitals, or PII.
class ZeroPhiDietaryContext {
  ZeroPhiDietaryContext({
    required this.date,
    required this.kcalTargetPerDay,
    required this.proteinTargetGPerDay,
    required this.proteinRemainingG,
    required this.minProteinPerMealG,
    required List<String> allergens,
    required this.requiresClinicalSupervision,
  }) : allergens = List.unmodifiable(allergens);

  final String date;
  final int? kcalTargetPerDay;
  final double? proteinTargetGPerDay;
  final double? proteinRemainingG;
  final double minProteinPerMealG;
  final List<String> allergens;

  /// Boolean flag only — never reveals underlying diagnosis or ICD-10.
  final bool requiresClinicalSupervision;

  Map<String, dynamic> toJson() => {
    'date': date,
    'kcalTargetPerDay': kcalTargetPerDay,
    'proteinTargetGPerDay': proteinTargetGPerDay,
    'proteinRemainingG': proteinRemainingG,
    'minProteinPerMealG': minProteinPerMealG,
    'allergens': allergens,
    'requiresClinicalSupervision': requiresClinicalSupervision,
  };
}

class LocalPromptPayload {
  LocalPromptPayload({
    required this.systemPrompt,
    required this.userPrompt,
    required List<String> allowedCorpusSnippets,
  }) : allowedCorpusSnippets = List.unmodifiable(allowedCorpusSnippets);

  final String systemPrompt;
  final String userPrompt;
  final List<String> allowedCorpusSnippets;
}

enum AgentBriefMode { l0Deterministic, l0RedFlagShortCircuit }

class AgentDailyBrief {
  AgentDailyBrief({
    required this.date,
    required this.mode,
    required this.redFlagShortCircuit,
    required List<AgentBriefCard> cards,
    required List<BasketProteinSuggestion> mealSuggestions,
    required List<String> doctorQuestions,
    required this.zeroPhiDietaryContext,
    required List<String> corpusSnippets,
    required this.localPromptPayload,
  }) : cards = List.unmodifiable(cards),
       mealSuggestions = List.unmodifiable(mealSuggestions),
       doctorQuestions = List.unmodifiable(doctorQuestions),
       corpusSnippets = List.unmodifiable(corpusSnippets);

  final String date;
  final AgentBriefMode mode;
  final bool redFlagShortCircuit;
  final List<AgentBriefCard> cards;
  final List<BasketProteinSuggestion> mealSuggestions;
  final List<String> doctorQuestions;
  final ZeroPhiDietaryContext zeroPhiDietaryContext;
  final List<String> corpusSnippets;
  final LocalPromptPayload? localPromptPayload;
}

typedef LocalSynthesizerFn = Future<String> Function(LocalPromptPayload payload);

enum Capa2SynthesisStatus {
  disabledL0Only,
  blockedRedFlag,
  blockedNonLocalEndpoint,
  blockedCitationGate,
  verifiedL2,
}

class Capa2SynthesisOutcome {
  Capa2SynthesisOutcome({
    required this.status,
    required List<AgentBriefCard> fallbackCards,
    this.reason,
    this.text,
    this.gate,
  }) : fallbackCards = List.unmodifiable(fallbackCards);

  final Capa2SynthesisStatus status;
  final String? reason;
  final String? text;
  final CitationGateResult? gate;
  final List<AgentBriefCard> fallbackCards;
}

const Set<String> _loopbackHosts = {'localhost', '127.0.0.1', '::1', '[::1]'};

/// Verifies that a URL points strictly to a local loopback interface (zero PHI to cloud).
bool isLocalOnlyEndpoint(String rawUrl) {
  final parsed = Uri.tryParse(rawUrl.trim());
  if (parsed == null) return false;
  if (parsed.scheme != 'http' && parsed.scheme != 'https') return false;
  if (parsed.host.isEmpty) return false;
  return _loopbackHosts.contains(parsed.host.toLowerCase());
}

const Map<String, List<String>> _allergenKeywords = {
  'egg': ['huevo', 'huevos', 'egg'],
  'huevo': ['huevo', 'huevos', 'egg'],
  'dairy': ['leche', 'lacteo', 'lactosa', 'milk', 'dairy', 'queso'],
  'leche': ['leche', 'lacteo', 'lactosa', 'milk', 'dairy', 'queso'],
  'lactosa': ['leche', 'lacteo', 'lactosa', 'milk', 'dairy', 'queso'],
  'fish': ['pescado', 'tilapia', 'mojarra', 'bagre', 'fish'],
  'pescado': ['pescado', 'tilapia', 'mojarra', 'bagre', 'fish'],
  'shellfish': ['camaron', 'shrimp', 'marisco'],
  'camaron': ['camaron', 'shrimp', 'marisco'],
  'mariscos': ['camaron', 'shrimp', 'marisco'],
  'peanut': ['mani', 'cacahuate', 'peanut'],
  'peanuts': ['mani', 'cacahuate', 'peanut'],
  'mani': ['mani', 'cacahuate', 'peanut'],
  'legume': ['lenteja', 'frijol', 'legumbre', 'mani'],
  'oats': ['avena', 'oats'],
  'avena': ['avena', 'oats'],
  'poultry': ['pollo', 'pechuga', 'chicken'],
  'pollo': ['pollo', 'pechuga', 'chicken'],
  'pork': ['cerdo', 'pork'],
  'cerdo': ['cerdo', 'pork'],
  'beef': ['res', 'beef'],
};

bool _matchesAllergen(GosBasketIngredient ingredient, List<String> allergens) {
  if (allergens.isEmpty) return false;
  final haystacks = <String>[
    normalizeGosQuery(ingredient.gosRef),
    normalizeGosQuery(ingredient.name),
    normalizeGosQuery(ingredient.group.name),
    ...ingredient.aliases.map(normalizeGosQuery),
  ];

  for (final rawAllergen in allergens) {
    final norm = normalizeGosQuery(rawAllergen);
    if (norm.isEmpty) continue;
    final expanded = _allergenKeywords[norm] ?? [norm];
    for (final token in expanded) {
      if (haystacks.any((h) => h.contains(token))) {
        return true;
      }
    }
  }
  return false;
}

double _round1(double value) => (value * 10).round() / 10;

List<BasketProteinSuggestion> _buildProteinSuggestions(
  DailyNutritionEnergyReport report,
) {
  if (report.clinicalContext.redFlag.triggered ||
      report.clinicalContext.proteinCautionActive) {
    return const [];
  }

  final remaining = report.balance.proteinRemainingG;
  final needsProtein =
      (remaining != null && remaining >= 10) ||
      report.alerts.any(
        (a) =>
            a.code == NutritionEnergyAlertCode.lowBreakfastProtein ||
            a.code == NutritionEnergyAlertCode.lowDailyProtein,
      );

  if (!needsProtein) return const [];

  final targetGapG = (remaining != null && remaining > 0)
      ? (remaining < 35 ? remaining : 35.0)
      : report.targets.minProteinPerMealG;

  final candidates = kGosBaseBasket
      .where(
        (item) =>
            item.nutritionPer100g.proteinG >= 10 &&
            !_matchesAllergen(item, report.clinicalContext.allergens),
      )
      .toList()
    ..sort(
      (a, b) =>
          b.nutritionPer100g.proteinG.compareTo(a.nutritionPer100g.proteinG),
    );

  return candidates.take(3).map((item) {
    final gramsForGap =
        (((targetGapG / item.nutritionPer100g.proteinG) * 100) / 10).ceil() * 10;
    final minG = item.defaultPortionG.round();
    final clampedGrams = gramsForGap < minG
        ? minG
        : (gramsForGap > 200 ? 200 : gramsForGap);
    final factor = clampedGrams / 100.0;
    final proteinG = _round1(item.nutritionPer100g.proteinG * factor);
    final calories = (item.nutritionPer100g.calories * factor).round();

    return BasketProteinSuggestion(
      gosRef: item.gosRef,
      name: item.name,
      suggestedGrams: clampedGrams,
      calories: calories,
      proteinG: proteinG,
      fdcId: item.fdcId,
      sourceUrl: item.sourceUrl,
      rationale:
          '$clampedGrams g aportan $proteinG g de proteína y $calories kcal (${item.fdcId}).',
    );
  }).toList();
}

List<String> _buildDoctorQuestions(DailyNutritionEnergyReport report) {
  final questions = <String>[];

  if (report.clinicalContext.proteinCautionActive) {
    questions.add(
      'Dado mi historial clínico registrado, ¿cuál es mi techo seguro de proteína diaria en g/kg/día?',
    );
  }
  if (report.alerts.any(
    (a) => a.code == NutritionEnergyAlertCode.lowCalfCircumference,
  )) {
    questions.add(
      'Mi perímetro de pantorrilla está por debajo del umbral de tamizaje; ¿conviene evaluar masa muscular y fuerza (dinamometría o DEXA)?',
    );
  }
  if (report.alerts.any(
    (a) => a.code == NutritionEnergyAlertCode.severeEnergyDeficit,
  )) {
    questions.add(
      'Mi balance energético diario muestra un déficit elevado; ¿cómo ajustamos ingesta y entrenamiento para proteger masa magra?',
    );
  }
  if (questions.isEmpty) {
    questions.add(
      '¿Mi distribución actual de proteína y sesiones de fuerza semanales se ajusta bien a mis objetivos y exámenes recientes?',
    );
  }
  return questions;
}

/// Builds a deterministic Capa 1 (L0) daily brief and optional Capa 2 local-only prompt payload.
AgentDailyBrief buildDailyAgentBrief(DailyNutritionEnergyReport report) {
  final zeroPhiDietaryContext = ZeroPhiDietaryContext(
    date: report.date,
    kcalTargetPerDay: report.targets.kcalPerDay,
    proteinTargetGPerDay: report.targets.proteinGPerDay,
    proteinRemainingG: report.balance.proteinRemainingG,
    minProteinPerMealG: report.targets.minProteinPerMealG,
    allergens: report.clinicalContext.allergens,
    requiresClinicalSupervision:
        report.clinicalContext.proteinCautionActive ||
        report.clinicalContext.redFlag.triggered,
  );

  if (report.clinicalContext.redFlag.triggered) {
    final redFlagCard = AgentBriefCard(
      id: 'red-flag-triage',
      title: 'Alerta prioritaria de triaje clínico',
      severity: BriefCardSeverity.redFlag,
      bullets: [
        report.clinicalContext.redFlag.guidance.isNotEmpty
            ? report.clinicalContext.redFlag.guidance
            : 'Se detectaron señales de alarma en los registros recientes. Busca atención médica urgente.',
        'Motivos detectados: ${report.clinicalContext.redFlag.reasons.join(', ')}.',
        'Las recomendaciones nutricionales automáticas y la síntesis generativa quedan pausadas hasta valoración médica.',
      ],
    );

    return AgentDailyBrief(
      date: report.date,
      mode: AgentBriefMode.l0RedFlagShortCircuit,
      redFlagShortCircuit: true,
      cards: [redFlagCard],
      mealSuggestions: const [],
      doctorQuestions: const [
        'Reporta de inmediato en urgencias los síntomas detectados y lleva tu lista de medicación activa.',
      ],
      zeroPhiDietaryContext: zeroPhiDietaryContext,
      corpusSnippets: report.corpusSnippets,
      localPromptPayload: null,
    );
  }

  final mealSuggestions = _buildProteinSuggestions(report);
  final doctorQuestions = _buildDoctorQuestions(report);

  final breakfastProtein = report.byMealType['breakfast']?.proteinG ?? 0;
  final lunchProtein = report.byMealType['lunch']?.proteinG ?? 0;
  final dinnerProtein = report.byMealType['dinner']?.proteinG ?? 0;
  final snackProtein = report.byMealType['snack']?.proteinG ?? 0;

  final energyCard = AgentBriefCard(
    id: 'energy-protein-balance',
    title: 'Balance energético y proteico del día',
    severity: report.alerts.any((a) => a.severity == AlertSeverity.warning)
        ? BriefCardSeverity.warning
        : BriefCardSeverity.info,
    bullets: [
      'Ingesta registrada: ${report.intake.calories} kcal y ${report.intake.proteinG} g de proteína en ${report.intake.mealsLogged} comidas.',
      report.totalExpenditureKcal != null
          ? 'Gasto estimado: ${report.totalExpenditureKcal} kcal (base ${report.baseTdeeKcal} kcal + ${report.workoutKcal} kcal de entrenamiento).'
          : 'Sin peso registrado suficiente para estimar TDEE completo.',
      (report.targets.proteinGPerDay != null &&
              report.targets.proteinGPerKg != null)
          ? 'Meta proteica diaria: ${report.targets.proteinGPerDay} g (${report.targets.proteinGPerKg} g/kg/día); faltan ${report.balance.proteinRemainingG ?? 0} g.'
          : 'Meta proteica diaria no calculada automáticamente (revisar peso o cautela clínica).',
    ],
  );

  final mealDistributionCard = AgentBriefCard(
    id: 'meal-distribution',
    title: 'Distribución por comida y estímulo muscular',
    severity: report.alerts.any(
            (a) =>
                a.code == NutritionEnergyAlertCode.lowBreakfastProtein ||
                a.code == NutritionEnergyAlertCode.lowStrengthFrequency,
          )
        ? BriefCardSeverity.warning
        : BriefCardSeverity.info,
    bullets: [
      'Desayuno: $breakfastProtein g de proteína (umbral por comida: ${report.targets.minProteinPerMealG} g).',
      'Almuerzo: $lunchProtein g · Cena: $dinnerProtein g · Snacks: $snackProtein g.',
      'Sesiones de fuerza en los últimos 7 días: ${report.strengthSessionsLast7Days}.',
    ],
  );

  final cards = <AgentBriefCard>[energyCard, mealDistributionCard];

  if (report.clinicalContext.proteinCautionActive) {
    cards.add(
      AgentBriefCard(
        id: 'clinical-protein-caution',
        title: 'Cautela clínica activa',
        severity: BriefCardSeverity.clinicalCaution,
        bullets: [
          'Motivos detectados en bóveda local: ${report.clinicalContext.proteinCautionReasons.join(', ')}.',
          'No se emitieron metas hiperproteicas automáticas ni sugerencias de carga proteica sin supervisión médica.',
        ],
      ),
    );
  }

  if (mealSuggestions.isNotEmpty) {
    cards.add(
      AgentBriefCard(
        id: 'gos-basket-suggestions',
        title: 'Opciones verificadas de la canasta base GOS (offline)',
        severity: BriefCardSeverity.info,
        bullets: mealSuggestions
            .map((s) => '${s.name}: ${s.rationale}')
            .toList(),
      ),
    );
  }

  final suggestionSnippets = mealSuggestions
      .map(
        (s) =>
            'Sugerencia GOS ${s.name}: ${s.suggestedGrams} g aportan ${s.proteinG} g proteína y ${s.calories} kcal (${s.fdcId}).',
      )
      .toList();

  final corpusSnippets = <String>[
    ...report.corpusSnippets,
    ...suggestionSnippets,
  ];

  final localPromptPayload = LocalPromptPayload(
    systemPrompt: [
      'Eres el asistente local-first de OrionHealth (Capa 2 sobre datos deterministas de Capa 1).',
      'Reglas estrictas ADR-ORION-002:',
      '1. Usa SOLO cifras y unidades presentes literalmente en el corpus entregado; no inventes dosis, gramos ni porcentajes.',
      '2. Tono claro, práctico y anti-nocebo en español.',
      '3. No diagnostiques ni prescribas medicamentos; incluye las preguntas para consulta médica si aplica.',
    ].join('\n'),
    userPrompt: [
      'Fecha: ${report.date}',
      'Corpus literal verificado:',
      ...corpusSnippets.map((line) => '- $line'),
      'Redacta un resumen breve y accionable para el usuario usando únicamente estos datos.',
    ].join('\n'),
    allowedCorpusSnippets: corpusSnippets,
  );

  return AgentDailyBrief(
    date: report.date,
    mode: AgentBriefMode.l0Deterministic,
    redFlagShortCircuit: false,
    cards: cards,
    mealSuggestions: mealSuggestions,
    doctorQuestions: doctorQuestions,
    zeroPhiDietaryContext: zeroPhiDietaryContext,
    corpusSnippets: corpusSnippets,
    localPromptPayload: localPromptPayload,
  );
}

/// Executes optional Capa 2 on-device LLM synthesis under strict ADR-ORION-002 fail-closed gates:
/// 1. Red-flag short-circuit
/// 2. Explicit `aiOptIn == true`
/// 3. Loopback-only endpoint enforcement (zero PHI to cloud)
/// 4. Fail-closed `CitationGate` verification against literal `corpusSnippets`
Future<Capa2SynthesisOutcome> runSafeCapa2Synthesis({
  required AgentDailyBrief brief,
  required AgentExecutionPolicy policy,
  required LocalSynthesizerFn synthesizer,
}) async {
  if (brief.redFlagShortCircuit || brief.localPromptPayload == null) {
    return Capa2SynthesisOutcome(
      status: Capa2SynthesisStatus.blockedRedFlag,
      reason:
          'Bandera roja activa: la síntesis generativa está bloqueada por ADR-ORION-002.',
      fallbackCards: brief.cards,
    );
  }

  if (!policy.aiOptIn || policy.provider == LocalLlmProvider.none) {
    return Capa2SynthesisOutcome(
      status: Capa2SynthesisStatus.disabledL0Only,
      reason:
          'Capa 2 desactivada (aiOptIn=false). Se entregan tarjetas deterministas L0.',
      fallbackCards: brief.cards,
    );
  }

  if (policy.localEndpointUrl != null &&
      policy.localEndpointUrl!.isNotEmpty &&
      !isLocalOnlyEndpoint(policy.localEndpointUrl!)) {
    return Capa2SynthesisOutcome(
      status: Capa2SynthesisStatus.blockedNonLocalEndpoint,
      reason:
          'Endpoint rechazado (${policy.localEndpointUrl}): ADR-ORION-002 prohíbe enviar PHI fuera de localhost.',
      fallbackCards: brief.cards,
    );
  }

  final generated = await synthesizer(brief.localPromptPayload!);
  final gate = verifyCitations(
    generated,
    brief.localPromptPayload!.allowedCorpusSnippets,
  );

  if (!gate.ok) {
    return Capa2SynthesisOutcome(
      status: Capa2SynthesisStatus.blockedCitationGate,
      reason:
          'CitationGate bloqueó cifras no respaldadas: ${gate.ungrounded.join(', ')}.',
      gate: gate,
      fallbackCards: brief.cards,
    );
  }

  return Capa2SynthesisOutcome(
    status: Capa2SynthesisStatus.verifiedL2,
    text: generated,
    gate: gate,
    fallbackCards: brief.cards,
  );
}
