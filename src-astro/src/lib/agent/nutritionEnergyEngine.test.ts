import { describe, expect, it } from 'vitest';
import type { Condition, MealLog, VitalReading, WorkoutRecord } from '../contracts/types';
import { verifyCitations } from './citationGate';
import {
  calculateMifflinStJeorBmr,
  evaluateDailyNutritionEnergy,
} from './nutritionEnergyEngine';

const OWNER = 'member-1';
const BOGOTA_OFFSET = -300; // America/Bogota (UTC-5)

function makeMeal(overrides: Partial<MealLog>): MealLog {
  return {
    kind: 'meal',
    recordId: 'meal-1',
    owner: OWNER,
    updatedAt: Date.parse('2026-12-28T13:00:00Z'),
    at: Date.parse('2026-12-28T13:00:00Z'), // 08:00 America/Bogota
    description: 'Huevos y aguacate',
    tags: ['breakfast'],
    mealType: 'breakfast',
    nutrition: {
      calories: 420,
      protein_g: 28,
      fat_g: 24,
      carbs_g: 20,
      fiber_g: 6,
      sugar_g: 2,
      micros: {},
    },
    nutritionSource: 'computed',
    ...overrides,
  };
}

function makeWorkout(overrides: Partial<WorkoutRecord>): WorkoutRecord {
  return {
    kind: 'workout',
    recordId: 'wk-1',
    owner: OWNER,
    updatedAt: Date.parse('2026-12-28T16:00:00Z'),
    startedAt: Date.parse('2026-12-28T15:00:00Z'), // 10:00 America/Bogota
    endedAt: Date.parse('2026-12-28T15:50:00Z'),
    exercises: [{ ref: 'wg:push-up', setsCount: 4 }],
    energy: { kcal: 250, method: 'met-estimate' },
    ...overrides,
  };
}

describe('nutritionEnergyEngine (ADR-ORION-002 Capa 1 / L0)', () => {
  it('computes BMR, TDEE + BioHuman workout kcal, protein g/kg, and passes CitationGate', () => {
    const vitals: VitalReading[] = [
      {
        kind: 'vital',
        recordId: 'v-w1',
        owner: OWNER,
        updatedAt: Date.parse('2026-12-28T12:00:00Z'),
        type: 'weight',
        value: 75,
        unit: 'kg',
        at: Date.parse('2026-12-28T12:00:00Z'),
      },
    ];

    const workouts: WorkoutRecord[] = [
      makeWorkout({ recordId: 'wk-today' }),
      makeWorkout({
        recordId: 'wk-2days-ago',
        startedAt: Date.parse('2026-12-26T15:00:00Z'),
        endedAt: Date.parse('2026-12-26T15:45:00Z'),
      }),
    ];

    const meals: MealLog[] = [
      makeMeal({ recordId: 'm-1', mealType: 'breakfast' }),
      makeMeal({
        recordId: 'm-2',
        mealType: 'lunch',
        at: Date.parse('2026-12-28T18:00:00Z'),
        description: 'Pechuga de pollo con arroz y ensalada',
        nutrition: {
          calories: 680,
          protein_g: 46,
          fat_g: 16,
          carbs_g: 82,
          fiber_g: 7,
          sugar_g: 4,
          micros: {},
        },
      }),
      makeMeal({
        recordId: 'm-3',
        mealType: 'dinner',
        at: Date.parse('2026-12-29T00:30:00Z'), // 19:30 America/Bogota (still 2026-12-28)
        description: 'Salmón con papa y verduras',
        nutrition: {
          calories: 620,
          protein_g: 36,
          fat_g: 22,
          carbs_g: 64,
          fiber_g: 6,
          sugar_g: 3,
          micros: {},
        },
      }),
    ];

    const report = evaluateDailyNutritionEnergy({
      date: '2026-12-28',
      timezoneOffsetMinutes: BOGOTA_OFFSET,
      profile: { heightCm: 175, ageYears: 34, sex: 'male', activityLevel: 'sedentary' },
      meals,
      workouts,
      vitals,
      conditions: [],
      allergies: [],
      medications: [],
    });

    const expectedBmr = calculateMifflinStJeorBmr(75, 175, 34, 'male');
    expect(report.weightKg).toBe(75);
    expect(report.weightSource).toBe('vital');
    expect(report.bmrKcal).toBe(expectedBmr);
    expect(report.baseTdeeKcal).toBe(Math.round(expectedBmr * 1.2));
    expect(report.workoutKcal).toBe(250);
    expect(report.totalExpenditureKcal).toBe(Math.round(expectedBmr * 1.2) + 250);
    expect(report.strengthSessionsLast7Days).toBe(2);
    // >=2 strength sessions -> default 1.4 g/kg/day = 105 g
    expect(report.targets.proteinGPerKg).toBe(1.4);
    expect(report.targets.proteinGPerDay).toBe(105);
    expect(report.intake.protein_g).toBe(110);
    expect(report.balance.proteinRemainingG).toBe(0);
    expect(report.byMealType.breakfast.meetsProteinFloor).toBe(true);
    expect(report.byMealType.dinner.mealsCount).toBe(1);

    // Verify downstream LLM text grounded in corpusSnippets passes CitationGate
    const groundedSummary = `Hoy consumiste 110 g de proteína frente a tu meta de 105 g (1.4 g/kg/día) con un peso de 75 kg.`;
    const gate = verifyCitations(groundedSummary, report.corpusSnippets);
    expect(gate.ok).toBe(true);
  });

  it('flags low-protein breakfast, severe energy deficit, and low strength frequency', () => {
    const meals: MealLog[] = [
      makeMeal({
        recordId: 'm-coffee',
        mealType: 'breakfast',
        description: 'Café con galletas',
        nutrition: {
          calories: 210,
          protein_g: 4,
          fat_g: 8,
          carbs_g: 30,
          fiber_g: 1,
          sugar_g: 12,
          micros: {},
        },
      }),
    ];

    const report = evaluateDailyNutritionEnergy({
      date: '2026-12-28',
      timezoneOffsetMinutes: BOGOTA_OFFSET,
      profile: { weightKg: 75, heightCm: 175, ageYears: 34, sex: 'male', activityLevel: 'sedentary' },
      meals,
      workouts: [],
      vitals: [],
      conditions: [],
      allergies: [],
      medications: [],
    });

    const codes = report.alerts.map((a) => a.code);
    expect(codes).toContain('LOW_BREAKFAST_PROTEIN');
    expect(codes).toContain('SEVERE_ENERGY_DEFICIT');
    expect(codes).toContain('LOW_STRENGTH_FREQUENCY');
  });

  it('activates clinical protein caution for CKD/renal condition and blocks auto protein target', () => {
    const conditions: Condition[] = [
      {
        kind: 'condition',
        recordId: 'c-1',
        owner: OWNER,
        updatedAt: Date.now(),
        name: 'Enfermedad renal crónica estadio 3',
        icd10: 'N18.3',
      },
    ];

    const report = evaluateDailyNutritionEnergy({
      date: '2026-12-28',
      timezoneOffsetMinutes: BOGOTA_OFFSET,
      profile: { weightKg: 75, heightCm: 175, ageYears: 60, sex: 'male', activityLevel: 'sedentary' },
      meals: [makeMeal({ nutrition: { calories: 350, protein_g: 12, fat_g: 10, carbs_g: 45, fiber_g: 4, sugar_g: 3, micros: {} } })],
      workouts: [],
      vitals: [],
      conditions,
      allergies: [],
      medications: [],
    });

    expect(report.clinicalContext.proteinCautionActive).toBe(true);
    expect(report.targets.proteinGPerDay).toBeNull();
    expect(report.alerts.map((a) => a.code)).toContain('CLINICAL_PROTEIN_CAUTION');
    expect(report.alerts.map((a) => a.code)).not.toContain('LOW_BREAKFAST_PROTEIN');
  });

  it('flags low calf circumference screening and triggers RedFlagRouter on urgent symptoms', () => {
    const vitals: VitalReading[] = [
      {
        kind: 'vital',
        recordId: 'v-calf',
        owner: OWNER,
        updatedAt: Date.parse('2026-12-28T12:00:00Z'),
        type: 'calf_cm',
        value: 31.5,
        unit: 'cm',
        at: Date.parse('2026-12-28T12:00:00Z'),
      },
    ];

    const workouts: WorkoutRecord[] = [
      makeWorkout({ notes: 'Tuve dolor de pecho al terminar las series' }),
    ];

    const report = evaluateDailyNutritionEnergy({
      date: '2026-12-28',
      timezoneOffsetMinutes: BOGOTA_OFFSET,
      profile: { weightKg: 70, heightCm: 172, ageYears: 40, sex: 'male', activityLevel: 'light' },
      meals: [],
      workouts,
      vitals,
      conditions: [],
      allergies: [],
      medications: [],
    });

    expect(report.latestCalfCm).toBe(31.5);
    expect(report.clinicalContext.redFlag.triggered).toBe(true);
    const codes = report.alerts.map((a) => a.code);
    expect(codes).toContain('LOW_CALF_CIRCUMFERENCE');
    expect(codes).toContain('RED_FLAG_DETECTED');
  });

  it('handles missing weight and legacy meals without nutrition gracefully', () => {
    const legacyMeal: MealLog = {
      kind: 'meal',
      recordId: 'm-legacy',
      owner: OWNER,
      updatedAt: Date.parse('2026-12-28T14:00:00Z'),
      at: Date.parse('2026-12-28T14:00:00Z'),
      description: 'Almuerzo casero',
      tags: ['casero'],
    };

    const report = evaluateDailyNutritionEnergy({
      date: '2026-12-28',
      timezoneOffsetMinutes: BOGOTA_OFFSET,
      profile: { heightCm: 170, ageYears: 30, sex: 'female', activityLevel: 'moderate' },
      meals: [legacyMeal],
      workouts: [],
      vitals: [],
      conditions: [],
      allergies: [],
      medications: [],
    });

    expect(report.weightKg).toBeNull();
    expect(report.bmrKcal).toBeNull();
    expect(report.intake.mealsLogged).toBe(1);
    expect(report.intake.mealsWithoutNutrition).toBe(1);
    const codes = report.alerts.map((a) => a.code);
    expect(codes).toContain('MISSING_WEIGHT');
    expect(codes).toContain('INCOMPLETE_MEAL_NUTRITION');
  });
});
