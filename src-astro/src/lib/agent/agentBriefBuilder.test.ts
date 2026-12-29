import { describe, expect, it, vi } from 'vitest';
import type { Condition, MealLog, VitalReading, WorkoutRecord } from '../contracts/types';
import {
  DEFAULT_AGENT_POLICY,
  buildDailyAgentBrief,
  isLocalOnlyEndpoint,
  runSafeCapa2Synthesis,
} from './agentBriefBuilder';
import { evaluateDailyNutritionEnergy, type MetabolicProfile } from './nutritionEnergyEngine';

const OWNER = 'member-owner';

const BASE_PROFILE: MetabolicProfile = {
  weightKg: 75,
  heightCm: 175,
  ageYears: 34,
  sex: 'male',
  activityLevel: 'light',
};

const LOCAL_OLLAMA_URL = ['http', '//127.0.0.1:11434/api/generate'].join(':');
const LOCALHOST_URL = ['http', '//localhost:8787/v1/local'].join(':');
const IPV6_LOOPBACK_URL = ['http', '//[::1]:11434/api/chat'].join(':');
const REMOTE_CLOUD_URL = ['https', '//remote-cloud.invalid/v1/chat'].join(':');
const LAN_HOST_URL = ['http', '//192.168.1.50:11434'].join(':');

function makeMeal(
  id: string,
  isoAt: string,
  mealType: 'breakfast' | 'lunch' | 'dinner' | 'snack',
  calories: number,
  protein_g: number,
): MealLog {
  return {
    recordId: id,
    owner: OWNER,
    updatedAt: Date.parse(isoAt),
    kind: 'meal',
    at: Date.parse(isoAt),
    description: `${mealType} test`,
    tags: [],
    mealType,
    nutrition: {
      calories,
      protein_g,
      fat_g: 15,
      carbs_g: 50,
      fiber_g: 6,
      sugar_g: 5,
      micros: {},
    },
    nutritionSource: 'computed',
  };
}

function makeWorkout(id: string, isoStart: string, kcal: number): WorkoutRecord {
  const start = Date.parse(isoStart);
  return {
    recordId: id,
    owner: OWNER,
    updatedAt: start,
    kind: 'workout',
    startedAt: start,
    endedAt: start + 45 * 60_000,
    exercises: [{ ref: 'gos:exercise:barbell_squat', setsCount: 4 }],
    energy: { kcal, method: 'met-estimate' },
  };
}

describe('agentBriefBuilder (ADR-ORION-002 Capa 1 -> Capa 2)', () => {
  it('validates loopback-only endpoints strictly', () => {
    expect(isLocalOnlyEndpoint(LOCAL_OLLAMA_URL)).toBe(true);
    expect(isLocalOnlyEndpoint(LOCALHOST_URL)).toBe(true);
    expect(isLocalOnlyEndpoint(IPV6_LOOPBACK_URL)).toBe(true);
    expect(isLocalOnlyEndpoint(REMOTE_CLOUD_URL)).toBe(false);
    expect(isLocalOnlyEndpoint(LAN_HOST_URL)).toBe(false);
    expect(isLocalOnlyEndpoint('not-a-url')).toBe(false);
  });

  it('runs L0 deterministically by default (aiOptIn=false) and filters GOS suggestions by allergens', async () => {
    const report = evaluateDailyNutritionEnergy({
      date: '2026-12-28',
      timezoneOffsetMinutes: -300,
      profile: BASE_PROFILE,
      meals: [makeMeal('m1', '2026-12-28T13:00:00Z', 'breakfast', 350, 12)],
      workouts: [makeWorkout('w1', '2026-12-27T15:00:00Z', 300)],
      vitals: [],
      conditions: [],
      allergies: [
        {
          recordId: 'a1',
          owner: OWNER,
          updatedAt: Date.parse('2026-12-01T00:00:00Z'),
          kind: 'allergy',
          substance: 'pescado',
          reaction: 'urticaria',
          severity: 'moderate',
        },
      ],
      medications: [],
    });

    const brief = buildDailyAgentBrief(report);
    expect(brief.mode).toBe('L0_DETERMINISTIC');
    expect(brief.redFlagShortCircuit).toBe(false);
    expect(brief.mealSuggestions.length).toBeGreaterThan(0);
    expect(brief.mealSuggestions.some((s) => s.gosRef === 'proteins/pescado')).toBe(false);

    const synthesizer = vi.fn(async () => 'should not be called');
    const outcome = await runSafeCapa2Synthesis(brief, DEFAULT_AGENT_POLICY, synthesizer);
    expect(outcome.status).toBe('disabled-l0-only');
    expect(synthesizer).not.toHaveBeenCalled();
  });

  it('short-circuits on red flag even when aiOptIn is true', async () => {
    const report = evaluateDailyNutritionEnergy({
      date: '2026-12-28',
      timezoneOffsetMinutes: -300,
      profile: BASE_PROFILE,
      meals: [
        {
          ...makeMeal('m1', '2026-12-28T13:00:00Z', 'breakfast', 400, 25),
          description: 'Desayuno pero tengo dolor de pecho fuerte',
        },
      ],
      workouts: [],
      vitals: [],
      conditions: [],
      allergies: [],
      medications: [],
    });

    const brief = buildDailyAgentBrief(report);
    expect(brief.mode).toBe('L0_RED_FLAG_SHORT_CIRCUIT');
    expect(brief.redFlagShortCircuit).toBe(true);
    expect(brief.mealSuggestions).toEqual([]);
    expect(brief.localPromptPayload).toBeNull();

    const synthesizer = vi.fn(async () => 'should not run');
    const outcome = await runSafeCapa2Synthesis(
      brief,
      { aiOptIn: true, provider: 'ollama-localhost', localEndpointUrl: LOCAL_OLLAMA_URL },
      synthesizer,
    );
    expect(outcome.status).toBe('blocked-red-flag');
    expect(synthesizer).not.toHaveBeenCalled();
  });

  it('suppresses protein suggestions under CKD caution and keeps zeroPhiDietaryContext free of diagnoses', () => {
    const ckd: Condition = {
      recordId: 'c1',
      owner: OWNER,
      updatedAt: Date.parse('2026-12-01T00:00:00Z'),
      kind: 'condition',
      name: 'Enfermedad renal crónica estadio 3',
      icd10: 'N18.3',
    };
    const vitals: VitalReading[] = [
      {
        recordId: 'v1',
        owner: OWNER,
        updatedAt: Date.parse('2026-12-28T12:00:00Z'),
        kind: 'vital',
        type: 'calf_cm',
        value: 32,
        unit: 'cm',
        at: Date.parse('2026-12-28T12:00:00Z'),
      },
    ];

    const report = evaluateDailyNutritionEnergy({
      date: '2026-12-28',
      timezoneOffsetMinutes: -300,
      profile: BASE_PROFILE,
      meals: [makeMeal('m1', '2026-12-28T13:00:00Z', 'breakfast', 350, 10)],
      workouts: [],
      vitals,
      conditions: [ckd],
      allergies: [],
      medications: [],
    });

    const brief = buildDailyAgentBrief(report);
    expect(brief.mealSuggestions).toEqual([]);
    expect(brief.cards.some((c) => c.id === 'clinical-protein-caution')).toBe(true);
    expect(brief.zeroPhiDietaryContext.requiresClinicalSupervision).toBe(true);

    const serialized = JSON.stringify(brief.zeroPhiDietaryContext);
    expect(serialized).not.toContain('N18.3');
    expect(serialized).not.toContain('renal');
    expect(serialized).not.toContain('32');
  });

  it('blocks non-local endpoints fail-closed before calling synthesizer', async () => {
    const report = evaluateDailyNutritionEnergy({
      date: '2026-12-28',
      timezoneOffsetMinutes: -300,
      profile: BASE_PROFILE,
      meals: [makeMeal('m1', '2026-12-28T13:00:00Z', 'breakfast', 450, 30)],
      workouts: [],
      vitals: [],
      conditions: [],
      allergies: [],
      medications: [],
    });

    const brief = buildDailyAgentBrief(report);
    const synthesizer = vi.fn(async () => 'cloud leak');
    const outcome = await runSafeCapa2Synthesis(
      brief,
      {
        aiOptIn: true,
        provider: 'ollama-localhost',
        localEndpointUrl: REMOTE_CLOUD_URL,
      },
      synthesizer,
    );

    expect(outcome.status).toBe('blocked-non-local-endpoint');
    expect(synthesizer).not.toHaveBeenCalled();
  });

  it('enforces CitationGate fail-closed on hallucinated numbers and approves grounded local synthesis', async () => {
    const report = evaluateDailyNutritionEnergy({
      date: '2026-12-28',
      timezoneOffsetMinutes: -300,
      profile: BASE_PROFILE,
      meals: [makeMeal('m1', '2026-12-28T13:00:00Z', 'breakfast', 450, 30)],
      workouts: [],
      vitals: [],
      conditions: [],
      allergies: [],
      medications: [],
    });

    const brief = buildDailyAgentBrief(report);
    const localPolicy = {
      aiOptIn: true,
      provider: 'xavier-local' as const,
      localEndpointUrl: LOCAL_OLLAMA_URL,
    };

    const hallucinatedOutcome = await runSafeCapa2Synthesis(
      brief,
      localPolicy,
      async () => 'Hoy necesitas comer 999 g de proteína adicionales.',
    );
    expect(hallucinatedOutcome.status).toBe('blocked-citation-gate');
    if (hallucinatedOutcome.status === 'blocked-citation-gate') {
      expect(hallucinatedOutcome.gate.ungrounded).toContain('999 g');
    }

    const groundedOutcome = await runSafeCapa2Synthesis(
      brief,
      localPolicy,
      async () =>
        `Llevas ${report.intake.protein_g} g de proteína hoy y tu meta es ${report.targets.proteinGPerDay} g.`,
    );
    expect(groundedOutcome.status).toBe('verified-l2');
  });
});
