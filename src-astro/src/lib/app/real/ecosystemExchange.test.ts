import { describe, expect, it } from 'vitest';
import { FakeKernel } from './kernel.fake';
import { createRecordsService } from './records';
import {
  exportDietaryProfileFile,
  generateUlid,
  importSwalHealthFile,
} from './ecosystemExchange';

const SUBJECT_A = 'subj_01J9Z0K8M3Q2W4E6R8T0Y2V4N6';
const SUBJECT_B = 'subj_01J9Z0K8M3Q2W4E6R8T0Y2V4N7';

describe('ecosystemExchange (swal.health/v1)', () => {
  it('imports BioHuman workout-session and deduplicates by ULID on re-import', async () => {
    const kernel = await FakeKernel.create();
    const records = createRecordsService(kernel);
    const owner = kernel.memberId();

    const payload = JSON.stringify([
      {
        schema: 'swal.health/v1/workout-session',
        id: '01J9Z0K8M3Q2W4E6R8T0Y2V4A1',
        subject: SUBJECT_A,
        createdAt: '2026-12-28T13:00:00Z',
        source: { app: 'training', version: '0.3.1' },
        data: {
          startedAt: '2026-12-28T12:00:00Z',
          endedAt: '2026-12-28T12:48:00Z',
          routineId: 'push-a',
          exercises: [
            {
              ref: 'wg:push-up',
              sets: [
                { reps: 15, rir: 2 },
                { reps: 14, rir: 1 },
              ],
            },
          ],
          energy: { kcal: 245, method: 'met-estimate' },
          perceivedEffort: 7,
          notes: 'Sesión calistenia',
        },
      },
    ]);

    const first = await importSwalHealthFile(payload, records, owner);
    expect(first.imported).toBe(1);
    expect(first.skippedDuplicates).toBe(0);
    expect(first.errors).toHaveLength(0);
    expect(first.subject).toBe(SUBJECT_A);

    const saved = await records.list('workout', owner);
    expect(saved).toHaveLength(1);
    expect(saved[0]!.energy).toEqual({ kcal: 245, method: 'met-estimate' });
    expect(saved[0]!.exercises[0]!.setsCount).toBe(2);

    const second = await importSwalHealthFile(payload, records, owner);
    expect(second.imported).toBe(0);
    expect(second.skippedDuplicates).toBe(1);
    expect(second.errors).toHaveLength(0);
  });

  it('imports bodyweight-log into VitalReading with LOINC 29463-7', async () => {
    const kernel = await FakeKernel.create();
    const records = createRecordsService(kernel);
    const owner = kernel.memberId();

    const payload = JSON.stringify([
      {
        schema: 'swal.health/v1/bodyweight-log',
        id: '01J9Z0K8M3Q2W4E6R8T0Y2V4A2',
        subject: SUBJECT_A,
        createdAt: '2026-12-28T08:00:00Z',
        source: { app: 'training', version: '0.3.1' },
        data: {
          entries: [
            { date: '2026-12-27', weightKg: 74.2 },
            { date: '2026-12-28', weightKg: 74.0 },
          ],
        },
      },
    ]);

    const res = await importSwalHealthFile(payload, records, owner);
    expect(res.imported).toBe(2);
    expect(res.errors).toHaveLength(0);

    const vitals = await records.list('vital', owner);
    expect(vitals).toHaveLength(2);
    expect(vitals.every((v) => v.type === 'weight' && v.unit === 'kg' && v.loinc === '29463-7')).toBe(true);
  });

  it('imports meal-log with macros and GOS item refs', async () => {
    const kernel = await FakeKernel.create();
    const records = createRecordsService(kernel);
    const owner = kernel.memberId();

    const payload = JSON.stringify([
      {
        schema: 'swal.health/v1/meal-log',
        id: '01J9Z0K8M3Q2W4E6R8T0Y2V4A3',
        subject: SUBJECT_A,
        createdAt: '2026-12-28T07:30:00Z',
        source: { app: 'orionhealth', version: '0.11.0' },
        gosDataset: '1.4.0+sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        data: {
          consumedAt: '2026-12-28T07:25:00Z',
          mealType: 'breakfast',
          items: [
            { ref: 'gos:ingredient/huevo', grams: 180 },
            { ref: 'gos:ingredient/aguacate', grams: 80 },
          ],
          nutrition: {
            calories: 385,
            protein_g: 23.4,
            fat_g: 28.1,
            carbs_g: 8.2,
            fiber_g: 5.4,
            sugar_g: 1.2,
            micros: { leucine_g: 2.1 },
          },
          nutritionSource: 'computed',
          origin: { app: 'orionhealth' },
        },
      },
    ]);

    const res = await importSwalHealthFile(payload, records, owner);
    expect(res.imported).toBe(1);
    expect(res.errors).toHaveLength(0);

    const meals = await records.list('meal', owner);
    expect(meals).toHaveLength(1);
    expect(meals[0]!.mealType).toBe('breakfast');
    expect(meals[0]!.nutrition?.protein_g).toBe(23.4);
    expect(meals[0]!.items).toHaveLength(2);
  });

  it('rejects invalid timestamps, negative nutrition, and mixed subjects in one file', async () => {
    const kernel = await FakeKernel.create();
    const records = createRecordsService(kernel);
    const owner = kernel.memberId();

    const payload = JSON.stringify([
      {
        schema: 'swal.health/v1/workout-session',
        id: '01J9Z0K8M3Q2W4E6R8T0Y2V4B1',
        subject: SUBJECT_A,
        createdAt: '2026-12-28T13:00:00Z',
        source: { app: 'training', version: '0.3.1' },
        data: {
          startedAt: '2026-12-28T13:00:00Z',
          endedAt: '2026-12-28T12:00:00Z',
          exercises: [{ ref: 'wg:push-up', sets: [{ reps: 10 }] }],
        },
      },
      {
        schema: 'swal.health/v1/meal-log',
        id: '01J9Z0K8M3Q2W4E6R8T0Y2V4B2',
        subject: SUBJECT_A,
        createdAt: '2026-12-28T13:00:00Z',
        source: { app: 'orionhealth', version: '0.11.0' },
        data: {
          consumedAt: '2026-12-28T12:30:00Z',
          mealType: 'lunch',
          items: [{ ref: 'gos:ingredient/pollo', grams: 150 }],
          nutrition: {
            calories: 250,
            protein_g: -5,
            fat_g: 6,
            carbs_g: 0,
            fiber_g: 0,
            sugar_g: 0,
            micros: {},
          },
          nutritionSource: 'declared',
        },
      },
      {
        schema: 'swal.health/v1/bodyweight-log',
        id: '01J9Z0K8M3Q2W4E6R8T0Y2V4B3',
        subject: SUBJECT_B,
        createdAt: '2026-12-28T13:00:00Z',
        source: { app: 'training', version: '0.3.1' },
        data: { entries: [{ date: '2026-12-28', weightKg: 70 }] },
      },
    ]);

    const res = await importSwalHealthFile(payload, records, owner);
    expect(res.imported).toBe(0);
    expect(res.errors).toHaveLength(3);
    expect(res.errors[0]!.reason).toContain('endedAt');
    expect(res.errors[1]!.reason).toContain('non-negative');
    expect(res.errors[2]!.reason).toContain('Subject mismatch');
  });

  it('exports minimal-disclosure dietary-profile with zero PHI and valid ULID', () => {
    const ulid = generateUlid();
    expect(ulid).toMatch(/^[0-7][0-9A-HJKMNP-TV-Z]{25}$/);

    const json = exportDietaryProfileFile({
      subject: SUBJECT_A,
      allergens: ['gos:allergen/peanut', 'gos:allergen/peanut'],
      diets: ['gos:diet/high-protein'],
      targets: { kcalPerDay: 2450, proteinGPerDay: 115 },
      expiresAt: '2027-01-28T00:00:00Z',
    });

    const parsed = JSON.parse(json) as Array<Record<string, unknown>>;
    expect(parsed).toHaveLength(1);
    expect(parsed[0]!.schema).toBe('swal.health/v1/dietary-profile');
    expect(parsed[0]!.subject).toBe(SUBJECT_A);

    const data = parsed[0]!.data as Record<string, unknown>;
    expect(Object.keys(data).sort()).toEqual(['allergens', 'diets', 'expiresAt', 'targets']);
    expect(data.allergens).toEqual(['gos:allergen/peanut']);
    expect(data.targets).toEqual({ kcalPerDay: 2450, proteinGPerDay: 115 });
  });
});
