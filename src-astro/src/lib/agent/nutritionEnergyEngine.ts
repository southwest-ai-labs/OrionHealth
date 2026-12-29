/**
 * ADR-ORION-002 Capa 1 (L0) — Deterministic Nutrition, Energy & Clinical Guardrail Engine.
 * Runs 100% in memory over the decrypted local vault (zero LLM, zero network, zero PHI leakage).
 *
 * Crosses:
 * - BMR/TDEE (Mifflin-St Jeor) + BioHuman `workout-session` MET energy expenditure
 * - Daily and per-meal protein/calorie intake from `swal.health/v1` `MealLog`
 * - Anthropometric signals (`weight`, `calf_cm` screening) and weekly resistance training frequency
 * - Clinical guardrails (`Condition`, `Allergy`, `Medication`, `RedFlagRouter`)
 *
 * Also emits literal `corpusSnippets` so any optional Capa 2 on-device LLM synthesis
 * can be verified fail-closed through `verifyCitations()` (`citationGate.ts`).
 */

import type {
  Allergy,
  Condition,
  DietaryProfileRecord,
  MealLog,
  MealType,
  Medication,
  VitalReading,
  WorkoutRecord,
} from '../contracts/types';
import { evaluateRedFlags, type RedFlagResult } from './redFlagRouter';

export type BiologicalSex = 'male' | 'female';
export type ActivityLevel = 'sedentary' | 'light' | 'moderate' | 'active';

export interface MetabolicProfile {
  /** Optional explicit weight; falls back to latest `weight` VitalReading if omitted. */
  weightKg?: number;
  heightCm: number;
  ageYears: number;
  sex: BiologicalSex;
  /**
   * When importing workouts from BioHuman, prefer 'sedentary' (1.2) or 'light' (1.375)
   * because workout kcal are added explicitly on top of base TDEE.
   */
  activityLevel: ActivityLevel;
  /** Optional override (g/kg/day). Default: 1.2 (or 1.4 if >=2 strength sessions/week and no renal caution). */
  proteinTargetGPerKg?: number;
  /** Per-meal protein floor for leucine trigger (default: 25 g). */
  minProteinPerMealG?: number;
  /** Threshold for severe caloric deficit warning (default: 600 kcal). */
  maxDeficitKcal?: number;
}

export interface DailyNutritionEnergyInput {
  /** Calendar date in YYYY-MM-DD format. */
  date: string;
  /** Local timezone offset in minutes relative to UTC (e.g. -300 for America/Bogota). Default: 0. */
  timezoneOffsetMinutes?: number;
  profile: MetabolicProfile;
  meals: MealLog[];
  workouts: WorkoutRecord[];
  vitals: VitalReading[];
  conditions: Condition[];
  allergies: Allergy[];
  medications: Medication[];
  dietaryProfile?: DietaryProfileRecord | null;
}

export type AlertSeverity = 'info' | 'warning' | 'clinical-caution' | 'red-flag';

export type NutritionEnergyAlertCode =
  | 'RED_FLAG_DETECTED'
  | 'CLINICAL_PROTEIN_CAUTION'
  | 'MISSING_WEIGHT'
  | 'SEVERE_ENERGY_DEFICIT'
  | 'LOW_BREAKFAST_PROTEIN'
  | 'LOW_DAILY_PROTEIN'
  | 'LOW_STRENGTH_FREQUENCY'
  | 'LOW_CALF_CIRCUMFERENCE'
  | 'INCOMPLETE_MEAL_NUTRITION';

export interface NutritionEnergyAlert {
  code: NutritionEnergyAlertCode;
  severity: AlertSeverity;
  message: string;
}

export interface MealTypeSummary {
  mealsCount: number;
  calories: number;
  protein_g: number;
  carbs_g: number;
  fat_g: number;
  meetsProteinFloor: boolean;
}

export interface DailyNutritionEnergyReport {
  date: string;
  weightKg: number | null;
  weightSource: 'profile' | 'vital' | 'missing';
  latestCalfCm: number | null;
  bmrKcal: number | null;
  baseTdeeKcal: number | null;
  workoutKcal: number;
  totalExpenditureKcal: number | null;
  strengthSessionsLast7Days: number;
  intake: {
    calories: number;
    protein_g: number;
    carbs_g: number;
    fat_g: number;
    fiber_g: number;
    sugar_g: number;
    mealsLogged: number;
    mealsWithoutNutrition: number;
  };
  byMealType: Record<MealType, MealTypeSummary>;
  targets: {
    kcalPerDay: number | null;
    proteinGPerDay: number | null;
    proteinGPerKg: number | null;
    minProteinPerMealG: number;
  };
  balance: {
    energyBalanceKcal: number | null;
    proteinRemainingG: number | null;
    proteinGPerKgActual: number | null;
  };
  clinicalContext: {
    redFlag: RedFlagResult;
    proteinCautionActive: boolean;
    proteinCautionReasons: string[];
    allergens: string[];
    activeMedications: string[];
  };
  alerts: NutritionEnergyAlert[];
  /** Literal grounded lines usable as corpus for ADR-ORION-002 CitationGate. */
  corpusSnippets: string[];
}

const ACTIVITY_MULTIPLIER: Record<ActivityLevel, number> = {
  sedentary: 1.2,
  light: 1.375,
  moderate: 1.55,
  active: 1.725,
};

const PROTEIN_CAUTION_NAME_RE =
  /\b(renal|ri[ñn][oó]n|nefropat|insuficiencia\s+renal|ckd|kidney|cirrosis|hep[aá]tic|gota|gout|anorexia|bulimia|trastorno\s+alimentario)\b/i;

const PROTEIN_CAUTION_ICD10_PREFIXES = ['N18', 'N19', 'K70', 'K72', 'K74', 'F50'];

const CALF_THRESHOLD_CM: Record<BiologicalSex, number> = {
  male: 34,
  female: 33,
};

const DAY_MS = 24 * 60 * 60 * 1000;

function round1(n: number): number {
  return Math.round(n * 10) / 10;
}

function round2(n: number): number {
  return Math.round(n * 100) / 100;
}

export function dayBoundsFromIsoDate(date: string, timezoneOffsetMinutes: number = 0): { startMs: number; endMs: number } {
  const utcMidnight = Date.parse(`${date}T00:00:00Z`);
  if (!Number.isFinite(utcMidnight)) {
    throw new Error(`Invalid YYYY-MM-DD date: ${date}`);
  }
  // If local time is UTC-5 (offset -300), local 00:00 is UTC 05:00 -> utcMidnight - (-300 * 60_000)
  const startMs = utcMidnight - timezoneOffsetMinutes * 60_000;
  return { startMs, endMs: startMs + DAY_MS };
}

export function calculateMifflinStJeorBmr(
  weightKg: number,
  heightCm: number,
  ageYears: number,
  sex: BiologicalSex,
): number {
  const base = 10 * weightKg + 6.25 * heightCm - 5 * ageYears;
  return Math.round(sex === 'male' ? base + 5 : base - 161);
}

function latestVitalValue(vitals: VitalReading[], type: VitalReading['type'], maxAtMs: number): number | null {
  let latest: VitalReading | null = null;
  for (const v of vitals) {
    if (v.deleted || v.type !== type || v.at > maxAtMs) continue;
    if (!latest || v.at > latest.at) {
      latest = v;
    }
  }
  return latest && Number.isFinite(latest.value) && latest.value > 0 ? latest.value : null;
}

function detectProteinCaution(conditions: Condition[]): string[] {
  const reasons: string[] = [];
  for (const c of conditions) {
    if (c.deleted) continue;
    const icd = (c.icd10 ?? '').trim().toUpperCase();
    const icdMatch = icd !== '' && PROTEIN_CAUTION_ICD10_PREFIXES.some((prefix) => icd.startsWith(prefix));
    const textMatch = PROTEIN_CAUTION_NAME_RE.test(`${c.name} ${c.notes ?? ''}`);
    if (icdMatch || textMatch) {
      reasons.push(icd ? `${c.name} (${icd})` : c.name);
    }
  }
  return reasons;
}

function emptyMealSummary(): MealTypeSummary {
  return {
    mealsCount: 0,
    calories: 0,
    protein_g: 0,
    carbs_g: 0,
    fat_g: 0,
    meetsProteinFloor: false,
  };
}

export function evaluateDailyNutritionEnergy(input: DailyNutritionEnergyInput): DailyNutritionEnergyReport {
  const tzOffset = input.timezoneOffsetMinutes ?? 0;
  const { startMs, endMs } = dayBoundsFromIsoDate(input.date, tzOffset);
  const sevenDaysStartMs = endMs - 7 * DAY_MS;

  const minProteinPerMealG = input.profile.minProteinPerMealG ?? 25;
  const maxDeficitKcal = input.profile.maxDeficitKcal ?? 600;

  const dayMeals = input.meals.filter((m) => !m.deleted && m.at >= startMs && m.at < endMs);
  const dayWorkouts = input.workouts.filter((w) => !w.deleted && w.startedAt >= startMs && w.startedAt < endMs);
  const weekWorkouts = input.workouts.filter((w) => !w.deleted && w.startedAt >= sevenDaysStartMs && w.startedAt < endMs);

  // 1. Urgent red-flag check across today's free-text entries (ADR-ORION-002 L0 short-circuit)
  const combinedText = [
    ...dayMeals.map((m) => m.description),
    ...dayWorkouts.map((w) => w.notes ?? ''),
  ].join(' | ');
  const redFlag = evaluateRedFlags(combinedText);

  // 2. Clinical guardrails
  const proteinCautionReasons = detectProteinCaution(input.conditions);
  const proteinCautionActive = proteinCautionReasons.length > 0;
  const allergens = [
    ...new Set(
      input.allergies
        .filter((a) => !a.deleted)
        .map((a) => a.substance.trim())
        .filter((s) => s.length > 0),
    ),
  ];
  const activeMedications = input.medications
    .filter((m) => !m.deleted && m.active)
    .map((m) => `${m.name} (${m.dose})`);

  // 3. Anthropometrics
  let weightKg: number | null = null;
  let weightSource: 'profile' | 'vital' | 'missing' = 'missing';
  if (typeof input.profile.weightKg === 'number' && Number.isFinite(input.profile.weightKg) && input.profile.weightKg > 0) {
    weightKg = input.profile.weightKg;
    weightSource = 'profile';
  } else {
    const vitalWeight = latestVitalValue(input.vitals, 'weight', endMs);
    if (vitalWeight !== null) {
      weightKg = vitalWeight;
      weightSource = 'vital';
    }
  }
  const latestCalfCm = latestVitalValue(input.vitals, 'calf_cm', endMs);

  // 4. Energy expenditure (BMR + Base TDEE + BioHuman workout kcal)
  const workoutKcal = Math.round(
    dayWorkouts.reduce((acc, w) => acc + (w.energy && Number.isFinite(w.energy.kcal) ? Math.max(0, w.energy.kcal) : 0), 0),
  );
  const bmrKcal =
    weightKg !== null
      ? calculateMifflinStJeorBmr(weightKg, input.profile.heightCm, input.profile.ageYears, input.profile.sex)
      : null;
  const baseTdeeKcal =
    bmrKcal !== null ? Math.round(bmrKcal * ACTIVITY_MULTIPLIER[input.profile.activityLevel]) : null;
  const totalExpenditureKcal = baseTdeeKcal !== null ? baseTdeeKcal + workoutKcal : null;

  // 5. Meal intake & per-meal protein distribution
  const byMealType: Record<MealType, MealTypeSummary> = {
    breakfast: emptyMealSummary(),
    lunch: emptyMealSummary(),
    dinner: emptyMealSummary(),
    snack: emptyMealSummary(),
  };

  let totalCalories = 0;
  let totalProtein = 0;
  let totalCarbs = 0;
  let totalFat = 0;
  let totalFiber = 0;
  let totalSugar = 0;
  let mealsWithoutNutrition = 0;

  for (const meal of dayMeals) {
    const bucketKey: MealType = meal.mealType ?? 'snack';
    const bucket = byMealType[bucketKey];
    bucket.mealsCount += 1;

    if (!meal.nutrition) {
      mealsWithoutNutrition += 1;
      continue;
    }

    totalCalories += meal.nutrition.calories;
    totalProtein += meal.nutrition.protein_g;
    totalCarbs += meal.nutrition.carbs_g;
    totalFat += meal.nutrition.fat_g;
    totalFiber += meal.nutrition.fiber_g;
    totalSugar += meal.nutrition.sugar_g;

    bucket.calories = Math.round(bucket.calories + meal.nutrition.calories);
    bucket.protein_g = round1(bucket.protein_g + meal.nutrition.protein_g);
    bucket.carbs_g = round1(bucket.carbs_g + meal.nutrition.carbs_g);
    bucket.fat_g = round1(bucket.fat_g + meal.nutrition.fat_g);
  }

  for (const key of ['breakfast', 'lunch', 'dinner', 'snack'] as const) {
    byMealType[key].meetsProteinFloor = byMealType[key].protein_g >= minProteinPerMealG;
  }

  // 6. Targets (honoring non-expired dietary-profile or safe deterministic defaults)
  const profileValid =
    input.dietaryProfile != null &&
    !input.dietaryProfile.deleted &&
    Date.parse(input.dietaryProfile.expiresAt) > startMs;

  const strengthSessionsLast7Days = weekWorkouts.length;
  let effectiveProteinGPerKg: number | null = null;
  if (proteinCautionActive) {
    // Never auto-escalate protein when renal/hepatic/ED clinical caution is present.
    effectiveProteinGPerKg = null;
  } else if (typeof input.profile.proteinTargetGPerKg === 'number' && input.profile.proteinTargetGPerKg > 0) {
    effectiveProteinGPerKg = input.profile.proteinTargetGPerKg;
  } else {
    effectiveProteinGPerKg = strengthSessionsLast7Days >= 2 ? 1.4 : 1.2;
  }

  const targetKcalPerDay =
    profileValid && input.dietaryProfile?.targets.kcalPerDay !== undefined
      ? Math.round(input.dietaryProfile.targets.kcalPerDay)
      : totalExpenditureKcal;

  const targetProteinGPerDay =
    proteinCautionActive
      ? null
      : profileValid && input.dietaryProfile?.targets.proteinGPerDay !== undefined
        ? round1(input.dietaryProfile.targets.proteinGPerDay)
        : weightKg !== null && effectiveProteinGPerKg !== null
          ? round1(weightKg * effectiveProteinGPerKg)
          : null;

  // 7. Balances
  const roundedCalories = Math.round(totalCalories);
  const roundedProtein = round1(totalProtein);
  const energyBalanceKcal = totalExpenditureKcal !== null ? roundedCalories - totalExpenditureKcal : null;
  const proteinRemainingG =
    targetProteinGPerDay !== null ? round1(Math.max(0, targetProteinGPerDay - roundedProtein)) : null;
  const proteinGPerKgActual = weightKg !== null ? round2(roundedProtein / weightKg) : null;

  // 8. Deterministic Alerts
  const alerts: NutritionEnergyAlert[] = [];

  if (redFlag.triggered) {
    alerts.push({
      code: 'RED_FLAG_DETECTED',
      severity: 'red-flag',
      message: redFlag.guidance,
    });
  }

  if (proteinCautionActive) {
    alerts.push({
      code: 'CLINICAL_PROTEIN_CAUTION',
      severity: 'clinical-caution',
      message: `Condición clínica sensible detectada (${proteinCautionReasons.join(', ')}). El ajuste automático de proteína alta está pausado; confirma tu meta proteica con tu médico tratante.`,
    });
  }

  if (weightKg === null) {
    alerts.push({
      code: 'MISSING_WEIGHT',
      severity: 'info',
      message: 'Registra tu peso en Vitales o importa un bodyweight-log de BioHuman para calcular TDEE y meta de proteína en g/kg.',
    });
  }

  if (mealsWithoutNutrition > 0) {
    alerts.push({
      code: 'INCOMPLETE_MEAL_NUTRITION',
      severity: 'info',
      message: `${mealsWithoutNutrition} comida(s) del día no tienen macros registrados; el balance energético y proteico puede estar subestimado.`,
    });
  }

  if (energyBalanceKcal !== null && dayMeals.length > 0 && energyBalanceKcal < -maxDeficitKcal) {
    alerts.push({
      code: 'SEVERE_ENERGY_DEFICIT',
      severity: 'warning',
      message: `Déficit energético pronunciado (${energyBalanceKcal} kcal respecto al gasto estimado de ${totalExpenditureKcal} kcal). Un déficit severo favorece el catabolismo muscular aunque ingieras proteína.`,
    });
  }

  if (byMealType.breakfast.mealsCount > 0 && !byMealType.breakfast.meetsProteinFloor && !proteinCautionActive) {
    alerts.push({
      code: 'LOW_BREAKFAST_PROTEIN',
      severity: 'warning',
      message: `Desayuno con baja proteína (${byMealType.breakfast.protein_g} g frente al umbral de ${minProteinPerMealG} g por comida). Incluye una fuente completa de proteína al iniciar el día.`,
    });
  }

  if (
    !proteinCautionActive &&
    targetProteinGPerDay !== null &&
    dayMeals.length >= 2 &&
    roundedProtein < targetProteinGPerDay * 0.8
  ) {
    alerts.push({
      code: 'LOW_DAILY_PROTEIN',
      severity: 'warning',
      message: `Ingesta proteica acumulada (${roundedProtein} g) por debajo de la meta diaria (${targetProteinGPerDay} g). Faltan ${proteinRemainingG} g.`,
    });
  }

  if (strengthSessionsLast7Days < 2) {
    alerts.push({
      code: 'LOW_STRENGTH_FREQUENCY',
      severity: 'info',
      message: `Solo ${strengthSessionsLast7Days} sesión(es) de entrenamiento registradas en los últimos 7 días. Apunta a 2-3 sesiones semanales de fuerza para preservar masa muscular.`,
    });
  }

  const calfThreshold = CALF_THRESHOLD_CM[input.profile.sex];
  if (latestCalfCm !== null && latestCalfCm < calfThreshold) {
    alerts.push({
      code: 'LOW_CALF_CIRCUMFERENCE',
      severity: 'clinical-caution',
      message: `Circunferencia de pantorrilla registrada (${latestCalfCm} cm) por debajo del umbral de tamizaje (${calfThreshold} cm). Comenta este hallazgo con tu médico para evaluar masa y fuerza muscular.`,
    });
  }

  // 9. Literal corpus snippets for ADR-ORION-002 CitationGate verification
  const corpusSnippets: string[] = [];
  if (weightKg !== null) corpusSnippets.push(`Peso actual: ${weightKg} kg.`);
  if (bmrKcal !== null) corpusSnippets.push(`TMB estimada: ${bmrKcal} kcal.`);
  if (baseTdeeKcal !== null) corpusSnippets.push(`Gasto basal (TDEE): ${baseTdeeKcal} kcal.`);
  corpusSnippets.push(`Gasto por entrenamiento BioHuman: ${workoutKcal} kcal.`);
  if (totalExpenditureKcal !== null) corpusSnippets.push(`Gasto energético total estimado: ${totalExpenditureKcal} kcal.`);
  corpusSnippets.push(
    `Ingesta registrada: ${roundedCalories} kcal, ${roundedProtein} g de proteína, ${round1(totalCarbs)} g de carbohidratos, ${round1(totalFat)} g de grasas.`,
  );
  if (targetProteinGPerDay !== null && effectiveProteinGPerKg !== null) {
    corpusSnippets.push(`Meta diaria de proteína: ${targetProteinGPerDay} g (${effectiveProteinGPerKg} g/kg/día).`);
  }
  if (proteinRemainingG !== null) {
    corpusSnippets.push(`Proteína restante del día: ${proteinRemainingG} g.`);
  }
  if (energyBalanceKcal !== null) {
    corpusSnippets.push(`Balance energético diario: ${energyBalanceKcal} kcal.`);
  }
  if (latestCalfCm !== null) {
    corpusSnippets.push(`Circunferencia de pantorrilla: ${latestCalfCm} cm (umbral de tamizaje: ${calfThreshold} cm).`);
  }
  corpusSnippets.push(`Sesiones de fuerza en últimos 7 días: ${strengthSessionsLast7Days}.`);

  return {
    date: input.date,
    weightKg,
    weightSource,
    latestCalfCm,
    bmrKcal,
    baseTdeeKcal,
    workoutKcal,
    totalExpenditureKcal,
    strengthSessionsLast7Days,
    intake: {
      calories: roundedCalories,
      protein_g: roundedProtein,
      carbs_g: round1(totalCarbs),
      fat_g: round1(totalFat),
      fiber_g: round1(totalFiber),
      sugar_g: round1(totalSugar),
      mealsLogged: dayMeals.length,
      mealsWithoutNutrition,
    },
    byMealType,
    targets: {
      kcalPerDay: targetKcalPerDay,
      proteinGPerDay: targetProteinGPerDay,
      proteinGPerKg: effectiveProteinGPerKg,
      minProteinPerMealG,
    },
    balance: {
      energyBalanceKcal,
      proteinRemainingG,
      proteinGPerKgActual,
    },
    clinicalContext: {
      redFlag,
      proteinCautionActive,
      proteinCautionReasons,
      allergens,
      activeMedications,
    },
    alerts,
    corpusSnippets,
  };
}
