/**
 * ADR-ORION-002 Capa 1 → Capa 2 Local-First Agent Brief Builder & Fail-Closed Bridge.
 *
 * Responsibilities:
 * 1. Build a 100% deterministic Capa 1 (L0) daily brief from `DailyNutritionEnergyReport`
 *    with anti-nocebo extractive cards, doctor-consultation prompts, and allergen-safe
 *    offline GOS base-basket protein suggestions.
 * 2. Enforce zero-PHI boundary for external meal planners (`zeroPhiDietaryContext`).
 * 3. Gate optional Capa 2 on-device LLM synthesis (`aiOptIn: false` by default,
 *    loopback-only endpoint enforcement, RedFlag short-circuit, and fail-closed
 *    `verifyCitations()` via `citationGate.ts`).
 */

import { verifyCitations, type CitationGateResult } from './citationGate';
import { GOS_BASE_BASKET, type GosBasketIngredient } from './gosBaseBasket';
import type { DailyNutritionEnergyReport } from './nutritionEnergyEngine';

export type LocalLlmProvider = 'none' | 'ollama-localhost' | 'webgpu-local' | 'xavier-local';

export interface AgentExecutionPolicy {
  /** ADR-ORION-002: false by default. Capa 2 never runs unless explicitly opted in. */
  aiOptIn: boolean;
  provider: LocalLlmProvider;
  /** Optional HTTP endpoint for local Ollama / Xavier bridge. Must be loopback-only. */
  localEndpointUrl?: string;
}

export const DEFAULT_AGENT_POLICY: AgentExecutionPolicy = {
  aiOptIn: false,
  provider: 'none',
};

export interface AgentBriefCard {
  id: string;
  title: string;
  severity: 'info' | 'warning' | 'clinical-caution' | 'red-flag';
  bullets: string[];
}

export interface BasketProteinSuggestion {
  gosRef: string;
  name: string;
  suggestedGrams: number;
  calories: number;
  protein_g: number;
  fdcId: string;
  sourceUrl: string;
  rationale: string;
}

/**
 * Zero-PHI summary safe to share with non-clinical meal planners (GOS / Fize / Xavier
 * non-vault tools). Never includes diagnoses, ICD-10 codes, medications, vitals, or PII.
 */
export interface ZeroPhiDietaryContext {
  date: string;
  kcalTargetPerDay: number | null;
  proteinTargetGPerDay: number | null;
  proteinRemainingG: number | null;
  minProteinPerMealG: number;
  allergens: string[];
  /** Boolean flag only — never reveals underlying diagnosis or ICD-10. */
  requiresClinicalSupervision: boolean;
}

export interface LocalPromptPayload {
  systemPrompt: string;
  userPrompt: string;
  allowedCorpusSnippets: string[];
}

export interface AgentDailyBrief {
  date: string;
  mode: 'L0_DETERMINISTIC' | 'L0_RED_FLAG_SHORT_CIRCUIT';
  redFlagShortCircuit: boolean;
  cards: AgentBriefCard[];
  mealSuggestions: BasketProteinSuggestion[];
  doctorQuestions: string[];
  zeroPhiDietaryContext: ZeroPhiDietaryContext;
  corpusSnippets: string[];
  localPromptPayload: LocalPromptPayload | null;
}

export type LocalSynthesizerFn = (payload: LocalPromptPayload) => Promise<string>;

export type Capa2SynthesisOutcome =
  | {
      status: 'disabled-l0-only';
      reason: string;
      fallbackCards: AgentBriefCard[];
    }
  | {
      status: 'blocked-red-flag';
      reason: string;
      fallbackCards: AgentBriefCard[];
    }
  | {
      status: 'blocked-non-local-endpoint';
      reason: string;
      fallbackCards: AgentBriefCard[];
    }
  | {
      status: 'blocked-citation-gate';
      reason: string;
      gate: CitationGateResult;
      fallbackCards: AgentBriefCard[];
    }
  | {
      status: 'verified-l2';
      text: string;
      gate: CitationGateResult;
      fallbackCards: AgentBriefCard[];
    };

const LOOPBACK_HOSTS = new Set(['localhost', '127.0.0.1', '[::1]', '::1']);

/**
 * Verifies that a URL points strictly to a local loopback interface (zero PHI to cloud).
 */
export function isLocalOnlyEndpoint(rawUrl: string): boolean {
  try {
    const parsed = new URL(rawUrl);
    if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
      return false;
    }
    return LOOPBACK_HOSTS.has(parsed.hostname.toLowerCase());
  } catch {
    return false;
  }
}

function normalizeToken(value: string): string {
  return value
    .trim()
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '');
}

const ALLERGEN_KEYWORDS: Record<string, readonly string[]> = {
  egg: ['huevo', 'huevos', 'egg'],
  huevo: ['huevo', 'huevos', 'egg'],
  dairy: ['leche', 'lacteo', 'lactosa', 'milk', 'dairy', 'queso'],
  leche: ['leche', 'lacteo', 'lactosa', 'milk', 'dairy'],
  lactosa: ['leche', 'lacteo', 'lactosa', 'milk', 'dairy'],
  fish: ['pescado', 'tilapia', 'mojarra', 'bagre', 'fish'],
  pescado: ['pescado', 'tilapia', 'mojarra', 'bagre', 'fish'],
  legume: ['lenteja', 'frijol', 'legumbre'],
  oats: ['avena', 'oats'],
  avena: ['avena', 'oats'],
  poultry: ['pollo', 'pechuga', 'chicken'],
  pollo: ['pollo', 'pechuga', 'chicken'],
};

function matchesAllergen(ingredient: GosBasketIngredient, allergens: readonly string[]): boolean {
  if (allergens.length === 0) return false;
  const haystacks = [
    normalizeToken(ingredient.gosRef),
    normalizeToken(ingredient.name),
    normalizeToken(ingredient.group),
    ...ingredient.aliases.map(normalizeToken),
  ];

  for (const rawAllergen of allergens) {
    const normAllergen = normalizeToken(rawAllergen);
    if (!normAllergen) continue;
    const expanded = ALLERGEN_KEYWORDS[normAllergen] ?? [normAllergen];
    for (const token of expanded) {
      if (haystacks.some((h) => h.includes(token))) {
        return true;
      }
    }
  }
  return false;
}

function round1(value: number): number {
  return Math.round(value * 10) / 10;
}

function buildProteinSuggestions(report: DailyNutritionEnergyReport): BasketProteinSuggestion[] {
  if (report.clinicalContext.redFlag.triggered || report.clinicalContext.proteinCautionActive) {
    return [];
  }

  const remaining = report.balance.proteinRemainingG;
  const needsProtein =
    (remaining !== null && remaining >= 10) ||
    report.alerts.some((a) => a.code === 'LOW_BREAKFAST_PROTEIN' || a.code === 'LOW_DAILY_PROTEIN');

  if (!needsProtein) {
    return [];
  }

  const targetGapG = remaining !== null && remaining > 0 ? Math.min(remaining, 35) : report.targets.minProteinPerMealG;

  const candidates = GOS_BASE_BASKET.filter(
    (item) =>
      item.nutritionPer100g.protein_g >= 10 &&
      !matchesAllergen(item, report.clinicalContext.allergens),
  ).sort((a, b) => b.nutritionPer100g.protein_g - a.nutritionPer100g.protein_g);

  return candidates.slice(0, 3).map((item) => {
    const gramsForGap = Math.ceil((targetGapG / item.nutritionPer100g.protein_g) * 100 / 10) * 10;
    const clampedGrams = Math.max(item.defaultPortionG, Math.min(gramsForGap, 200));
    const factor = clampedGrams / 100;
    const proteinG = round1(item.nutritionPer100g.protein_g * factor);
    const calories = Math.round(item.nutritionPer100g.calories * factor);

    return {
      gosRef: item.gosRef,
      name: item.name,
      suggestedGrams: clampedGrams,
      calories,
      protein_g: proteinG,
      fdcId: item.fdcId,
      sourceUrl: item.sourceUrl,
      rationale: `${clampedGrams} g aportan ${proteinG} g de proteína y ${calories} kcal (${item.fdcId}).`,
    };
  });
}

function buildDoctorQuestions(report: DailyNutritionEnergyReport): string[] {
  const questions: string[] = [];

  if (report.clinicalContext.proteinCautionActive) {
    questions.push(
      'Dado mi historial clínico registrado, ¿cuál es mi techo seguro de proteína diaria en g/kg/día?',
    );
  }
  if (report.alerts.some((a) => a.code === 'LOW_CALF_CIRCUMFERENCE')) {
    questions.push(
      'Mi perímetro de pantorrilla está por debajo del umbral de tamizaje; ¿conviene evaluar masa muscular y fuerza (dinamometría o DEXA)?',
    );
  }
  if (report.alerts.some((a) => a.code === 'SEVERE_ENERGY_DEFICIT')) {
    questions.push(
      'Mi balance energético diario muestra un déficit elevado; ¿cómo ajustamos ingesta y entrenamiento para proteger masa magra?',
    );
  }
  if (questions.length === 0) {
    questions.push(
      '¿Mi distribución actual de proteína y sesiones de fuerza semanales se ajusta bien a mis objetivos y exámenes recientes?',
    );
  }

  return questions;
}

/**
 * Builds a deterministic Capa 1 (L0) daily brief and optional Capa 2 local-only prompt payload.
 */
export function buildDailyAgentBrief(report: DailyNutritionEnergyReport): AgentDailyBrief {
  const zeroPhiDietaryContext: ZeroPhiDietaryContext = {
    date: report.date,
    kcalTargetPerDay: report.targets.kcalPerDay,
    proteinTargetGPerDay: report.targets.proteinGPerDay,
    proteinRemainingG: report.balance.proteinRemainingG,
    minProteinPerMealG: report.targets.minProteinPerMealG,
    allergens: [...report.clinicalContext.allergens],
    requiresClinicalSupervision:
      report.clinicalContext.proteinCautionActive || report.clinicalContext.redFlag.triggered,
  };

  if (report.clinicalContext.redFlag.triggered) {
    const redFlagCard: AgentBriefCard = {
      id: 'red-flag-triage',
      title: 'Alerta prioritaria de triaje clínico',
      severity: 'red-flag',
      bullets: [
        report.clinicalContext.redFlag.guidance ||
          'Se detectaron señales de alarma en los registros recientes. Busca atención médica urgente.',
        `Motivos detectados: ${report.clinicalContext.redFlag.reasons.join(', ')}.`,
        'Las recomendaciones nutricionales automáticas y la síntesis generativa quedan pausadas hasta valoración médica.',
      ],
    };

    return {
      date: report.date,
      mode: 'L0_RED_FLAG_SHORT_CIRCUIT',
      redFlagShortCircuit: true,
      cards: [redFlagCard],
      mealSuggestions: [],
      doctorQuestions: [
        'Reporta de inmediato en urgencias los síntomas detectados y lleva tu lista de medicación activa.',
      ],
      zeroPhiDietaryContext,
      corpusSnippets: [...report.corpusSnippets],
      localPromptPayload: null,
    };
  }

  const mealSuggestions = buildProteinSuggestions(report);
  const doctorQuestions = buildDoctorQuestions(report);

  const energyCard: AgentBriefCard = {
    id: 'energy-protein-balance',
    title: 'Balance energético y proteico del día',
    severity: report.alerts.some((a) => a.severity === 'warning') ? 'warning' : 'info',
    bullets: [
      `Ingesta registrada: ${report.intake.calories} kcal y ${report.intake.protein_g} g de proteína en ${report.intake.mealsLogged} comidas.`,
      report.totalExpenditureKcal !== null
        ? `Gasto estimado: ${report.totalExpenditureKcal} kcal (base ${report.baseTdeeKcal} kcal + ${report.workoutKcal} kcal de entrenamiento).`
        : 'Sin peso registrado suficiente para estimar TDEE completo.',
      report.targets.proteinGPerDay !== null && report.targets.proteinGPerKg !== null
        ? `Meta proteica diaria: ${report.targets.proteinGPerDay} g (${report.targets.proteinGPerKg} g/kg/día); faltan ${report.balance.proteinRemainingG ?? 0} g.`
        : 'Meta proteica diaria no calculada automáticamente (revisar peso o cautela clínica).',
    ],
  };

  const mealDistributionCard: AgentBriefCard = {
    id: 'meal-distribution',
    title: 'Distribución por comida y estímulo muscular',
    severity: report.alerts.some(
      (a) => a.code === 'LOW_BREAKFAST_PROTEIN' || a.code === 'LOW_STRENGTH_FREQUENCY',
    )
      ? 'warning'
      : 'info',
    bullets: [
      `Desayuno: ${report.byMealType.breakfast.protein_g} g de proteína (umbral por comida: ${report.targets.minProteinPerMealG} g).`,
      `Almuerzo: ${report.byMealType.lunch.protein_g} g · Cena: ${report.byMealType.dinner.protein_g} g · Snacks: ${report.byMealType.snack.protein_g} g.`,
      `Sesiones de fuerza en los últimos 7 días: ${report.strengthSessionsLast7Days}.`,
    ],
  };

  const cards: AgentBriefCard[] = [energyCard, mealDistributionCard];

  if (report.clinicalContext.proteinCautionActive) {
    cards.push({
      id: 'clinical-protein-caution',
      title: 'Cautela clínica activa',
      severity: 'clinical-caution',
      bullets: [
        `Motivos detectados en bóveda local: ${report.clinicalContext.proteinCautionReasons.join(', ')}.`,
        'No se emitieron metas hiperproteicas automáticas ni sugerencias de carga proteica sin supervisión médica.',
      ],
    });
  }

  if (mealSuggestions.length > 0) {
    cards.push({
      id: 'gos-basket-suggestions',
      title: 'Opciones verificadas de la canasta base GOS (offline)',
      severity: 'info',
      bullets: mealSuggestions.map((s) => `${s.name}: ${s.rationale}`),
    });
  }

  const suggestionSnippets = mealSuggestions.map(
    (s) =>
      `Sugerencia GOS ${s.name}: ${s.suggestedGrams} g aportan ${s.protein_g} g proteína y ${s.calories} kcal (${s.fdcId}).`,
  );

  const corpusSnippets = [...report.corpusSnippets, ...suggestionSnippets];

  const localPromptPayload: LocalPromptPayload = {
    systemPrompt: [
      'Eres el asistente local-first de OrionHealth (Capa 2 sobre datos deterministas de Capa 1).',
      'Reglas estrictas ADR-ORION-002:',
      '1. Usa SOLO cifras y unidades presentes literalmente en el corpus entregado; no inventes dosis, gramos ni porcentajes.',
      '2. Tono claro, práctico y anti-nocebo en español.',
      '3. No diagnostiques ni prescribas medicamentos; incluye las preguntas para consulta médica si aplica.',
    ].join('\n'),
    userPrompt: [
      `Fecha: ${report.date}`,
      'Corpus literal verificado:',
      ...corpusSnippets.map((line) => `- ${line}`),
      'Redacta un resumen breve y accionable para el usuario usando únicamente estos datos.',
    ].join('\n'),
    allowedCorpusSnippets: corpusSnippets,
  };

  return {
    date: report.date,
    mode: 'L0_DETERMINISTIC',
    redFlagShortCircuit: false,
    cards,
    mealSuggestions,
    doctorQuestions,
    zeroPhiDietaryContext,
    corpusSnippets,
    localPromptPayload,
  };
}

/**
 * Executes optional Capa 2 on-device LLM synthesis under strict ADR-ORION-002 fail-closed gates:
 * 1. Red-flag short-circuit
 * 2. Explicit `aiOptIn === true`
 * 3. Loopback-only endpoint enforcement (zero PHI to cloud)
 * 4. Fail-closed `CitationGate` verification against literal `corpusSnippets`
 */
export async function runSafeCapa2Synthesis(
  brief: AgentDailyBrief,
  policy: AgentExecutionPolicy,
  synthesizer: LocalSynthesizerFn,
): Promise<Capa2SynthesisOutcome> {
  if (brief.redFlagShortCircuit || brief.localPromptPayload === null) {
    return {
      status: 'blocked-red-flag',
      reason: 'Bandera roja activa: la síntesis generativa está bloqueada por ADR-ORION-002.',
      fallbackCards: brief.cards,
    };
  }

  if (!policy.aiOptIn || policy.provider === 'none') {
    return {
      status: 'disabled-l0-only',
      reason: 'Capa 2 desactivada (aiOptIn=false). Se entregan tarjetas deterministas L0.',
      fallbackCards: brief.cards,
    };
  }

  if (policy.localEndpointUrl && !isLocalOnlyEndpoint(policy.localEndpointUrl)) {
    return {
      status: 'blocked-non-local-endpoint',
      reason: `Endpoint rechazado (${policy.localEndpointUrl}): ADR-ORION-002 prohíbe enviar PHI fuera de localhost.`,
      fallbackCards: brief.cards,
    };
  }

  const generated = await synthesizer(brief.localPromptPayload);
  const gate = verifyCitations(generated, brief.corpusSnippets);

  if (!gate.ok) {
    return {
      status: 'blocked-citation-gate',
      reason: `CitationGate bloqueó cifras sin respaldo literal: ${gate.ungrounded.join(', ')}.`,
      gate,
      fallbackCards: brief.cards,
    };
  }

  return {
    status: 'verified-l2',
    text: generated,
    gate,
    fallbackCards: brief.cards,
  };
}
