// Local-first importer/exporter for the canonical `swal.health/v1` `.swalhealth.json` contract.
// Spec: apps/gastronomic-open-standard-GOS/docs/ecosystem/CONTRATO-DATOS.md
// Security: OrionHealth receives ecosystem records encrypted into the local vault; it only emits
// `dietary-profile` (allergens, diets, targets, expiresAt) — zero clinical PHI (no conditions,
// medications, or vitals).

import type { RecordsService } from '../../contracts/services';
import type {
  DietaryProfileRecord,
  DietaryTargets,
  MealItem,
  MealLog,
  MealNutrition,
  MealOrigin,
  MealType,
  VitalReading,
  WorkoutEnergy,
  WorkoutExerciseSummary,
  WorkoutRecord,
} from '../../contracts/types';

const ULID_RE = /^[0-7][0-9A-HJKMNP-TV-Z]{25}$/;
const SUBJECT_RE = /^subj_[0-7][0-9A-HJKMNP-TV-Z]{25}$/;
const SEMVER_RE = /^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?$/;
const DATE_ONLY_RE = /^\d{4}-\d{2}-\d{2}$/;
const CROCKFORD = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const VALID_SOURCE_APPS = new Set(['fize', 'training', 'orionhealth', 'gos']);
const VALID_MEAL_TYPES = new Set<MealType>(['breakfast', 'lunch', 'dinner', 'snack']);
const VALID_NUTRITION_SOURCES = new Set(['computed', 'declared', 'unknown']);
const VALID_ENERGY_METHODS = new Set(['met-estimate', 'device', 'declared', 'unknown']);
const LOINC_BODY_WEIGHT = '29463-7';

export interface SwHealthEnvelope {
  schema: string;
  id: string;
  subject: string;
  createdAt: string;
  source: {
    app: 'fize' | 'training' | 'orionhealth' | 'gos';
    version: string;
  };
  gosDataset?: string;
  data: Record<string, unknown>;
}

export interface EcosystemImportError {
  index: number;
  id?: string;
  reason: string;
}

export interface EcosystemImportResult {
  imported: number;
  skippedDuplicates: number;
  errors: EcosystemImportError[];
  subject: string | null;
}

export interface ExportDietaryProfileInput {
  subject: string;
  allergens: string[];
  diets: string[];
  targets: DietaryTargets;
  expiresAt: string;
  appVersion?: string;
}

function isPlainObject(v: unknown): v is Record<string, unknown> {
  return typeof v === 'object' && v !== null && !Array.isArray(v);
}

function isFiniteNonNegative(v: unknown): v is number {
  return typeof v === 'number' && Number.isFinite(v) && v >= 0;
}

function isFinitePositive(v: unknown): v is number {
  return typeof v === 'number' && Number.isFinite(v) && v > 0;
}

function parseIsoTimestamp(value: unknown): number | null {
  if (typeof value !== 'string' || !value.includes('T')) return null;
  const parsed = Date.parse(value);
  return Number.isFinite(parsed) ? parsed : null;
}

function parseCalendarDate(value: unknown): number | null {
  if (typeof value !== 'string' || !DATE_ONLY_RE.test(value)) return null;
  const parsed = Date.parse(`${value}T12:00:00Z`);
  return Number.isFinite(parsed) ? parsed : null;
}

export function generateUlid(nowMs: number = Date.now()): string {
  let time = Math.max(0, Math.floor(nowMs));
  const timeChars: string[] = new Array<string>(10);
  for (let i = 9; i >= 0; i--) {
    timeChars[i] = CROCKFORD[time % 32]!;
    time = Math.floor(time / 32);
  }
  const randomBytes = new Uint8Array(16);
  if (typeof crypto !== 'undefined' && typeof crypto.getRandomValues === 'function') {
    crypto.getRandomValues(randomBytes);
  } else {
    for (let i = 0; i < randomBytes.length; i++) {
      randomBytes[i] = Math.floor(Math.random() * 256);
    }
  }
  const randChars: string[] = new Array<string>(16);
  for (let i = 0; i < 16; i++) {
    randChars[i] = CROCKFORD[randomBytes[i]! & 31]!;
  }
  return `${timeChars.join('')}${randChars.join('')}`;
}

function validateEnvelope(raw: unknown): { ok: true; env: SwHealthEnvelope } | { ok: false; reason: string; id?: string } {
  if (!isPlainObject(raw)) return { ok: false, reason: 'Envelope must be a JSON object' };
  const id = typeof raw.id === 'string' ? raw.id : undefined;
  if (typeof raw.schema !== 'string' || !raw.schema.startsWith('swal.health/v1/')) {
    return { ok: false, id, reason: 'Unsupported or missing schema (expected swal.health/v1/*)' };
  }
  if (!id || !ULID_RE.test(id)) {
    return { ok: false, id, reason: 'Invalid ULID in envelope.id' };
  }
  if (typeof raw.subject !== 'string' || !SUBJECT_RE.test(raw.subject)) {
    return { ok: false, id, reason: 'Invalid pseudonymous subject (expected subj_<ULID>)' };
  }
  if (parseIsoTimestamp(raw.createdAt) === null) {
    return { ok: false, id, reason: 'Invalid ISO-8601 createdAt timestamp' };
  }
  if (!isPlainObject(raw.source) || typeof raw.source.app !== 'string' || !VALID_SOURCE_APPS.has(raw.source.app)) {
    return { ok: false, id, reason: 'Invalid source.app' };
  }
  if (typeof raw.source.version !== 'string' || !SEMVER_RE.test(raw.source.version)) {
    return { ok: false, id, reason: 'Invalid source.version (expected semver)' };
  }
  if (!isPlainObject(raw.data)) {
    return { ok: false, id, reason: 'Envelope data must be an object' };
  }
  const env: SwHealthEnvelope = {
    schema: raw.schema,
    id,
    subject: raw.subject,
    createdAt: raw.createdAt as string,
    source: {
      app: raw.source.app as SwHealthEnvelope['source']['app'],
      version: raw.source.version,
    },
    gosDataset: typeof raw.gosDataset === 'string' ? raw.gosDataset : undefined,
    data: raw.data,
  };
  return { ok: true, env };
}

function parseWorkoutRecord(env: SwHealthEnvelope, owner: string): { ok: true; record: WorkoutRecord } | { ok: false; reason: string } {
  const startedAt = parseIsoTimestamp(env.data.startedAt);
  const endedAt = parseIsoTimestamp(env.data.endedAt);
  if (startedAt === null || endedAt === null) {
    return { ok: false, reason: 'workout-session requires valid startedAt and endedAt timestamps' };
  }
  if (endedAt < startedAt) {
    return { ok: false, reason: 'workout-session endedAt cannot precede startedAt' };
  }
  if (!Array.isArray(env.data.exercises) || env.data.exercises.length === 0) {
    return { ok: false, reason: 'workout-session requires a non-empty exercises array' };
  }

  const exercises: WorkoutExerciseSummary[] = [];
  for (const ex of env.data.exercises) {
    if (!isPlainObject(ex) || typeof ex.ref !== 'string' || ex.ref.trim() === '' || !Array.isArray(ex.sets) || ex.sets.length === 0) {
      return { ok: false, reason: 'Each workout exercise requires ref and non-empty sets' };
    }
    exercises.push({
      ref: ex.ref,
      setsCount: ex.sets.length,
      topWeightKg: isFiniteNonNegative(ex.topWeightKg) ? ex.topWeightKg : undefined,
      notes: typeof ex.notes === 'string' && ex.notes.trim() !== '' ? ex.notes : undefined,
    });
  }

  let energy: WorkoutEnergy | undefined;
  if (env.data.energy !== undefined) {
    if (!isPlainObject(env.data.energy) || !isFiniteNonNegative(env.data.energy.kcal) || typeof env.data.energy.method !== 'string' || !VALID_ENERGY_METHODS.has(env.data.energy.method)) {
      return { ok: false, reason: 'Invalid workout-session energy object' };
    }
    energy = {
      kcal: env.data.energy.kcal,
      method: env.data.energy.method as WorkoutEnergy['method'],
    };
  }

  let perceivedEffort: number | undefined;
  if (env.data.perceivedEffort !== undefined) {
    if (typeof env.data.perceivedEffort !== 'number' || !Number.isFinite(env.data.perceivedEffort) || env.data.perceivedEffort < 0 || env.data.perceivedEffort > 10) {
      return { ok: false, reason: 'perceivedEffort must be between 0 and 10' };
    }
    perceivedEffort = env.data.perceivedEffort;
  }

  return {
    ok: true,
    record: {
      kind: 'workout',
      recordId: `ext:workout:${env.id}`,
      owner,
      updatedAt: Date.now(),
      startedAt,
      endedAt,
      routineId: typeof env.data.routineId === 'string' && env.data.routineId.trim() !== '' ? env.data.routineId : undefined,
      exercises,
      energy,
      perceivedEffort,
      notes: typeof env.data.notes === 'string' ? env.data.notes : undefined,
      sourceApp: env.source.app,
    },
  };
}

function parseBodyweightRecords(env: SwHealthEnvelope, owner: string): { ok: true; records: VitalReading[] } | { ok: false; reason: string } {
  if (!Array.isArray(env.data.entries) || env.data.entries.length === 0) {
    return { ok: false, reason: 'bodyweight-log requires a non-empty entries array' };
  }
  const records: VitalReading[] = [];
  for (const entry of env.data.entries) {
    if (!isPlainObject(entry)) {
      return { ok: false, reason: 'bodyweight-log entry must be an object' };
    }
    const at = parseCalendarDate(entry.date);
    if (at === null || !isFinitePositive(entry.weightKg) || entry.weightKg >= 500) {
      return { ok: false, reason: 'bodyweight-log entry requires YYYY-MM-DD date and physiological weightKg' };
    }
    records.push({
      kind: 'vital',
      recordId: `ext:weight:${entry.date as string}`,
      owner,
      updatedAt: Date.now(),
      type: 'weight',
      value: entry.weightKg,
      unit: 'kg',
      at,
      loinc: LOINC_BODY_WEIGHT,
    });
  }
  return { ok: true, records };
}

function parseMealRecord(env: SwHealthEnvelope, owner: string): { ok: true; record: MealLog } | { ok: false; reason: string } {
  const consumedAt = parseIsoTimestamp(env.data.consumedAt);
  if (consumedAt === null) {
    return { ok: false, reason: 'meal-log requires valid consumedAt timestamp' };
  }
  if (typeof env.data.mealType !== 'string' || !VALID_MEAL_TYPES.has(env.data.mealType as MealType)) {
    return { ok: false, reason: 'meal-log requires mealType in breakfast|lunch|dinner|snack' };
  }
  if (!Array.isArray(env.data.items) || env.data.items.length === 0) {
    return { ok: false, reason: 'meal-log requires non-empty items array' };
  }

  const items: MealItem[] = [];
  for (const rawItem of env.data.items) {
    if (!isPlainObject(rawItem) || typeof rawItem.ref !== 'string' || rawItem.ref.trim() === '') {
      return { ok: false, reason: 'Each meal-log item requires a non-empty ref' };
    }
    const hasGrams = rawItem.grams !== undefined;
    const hasServings = rawItem.servings !== undefined;
    if (hasGrams === hasServings) {
      return { ok: false, reason: 'Each meal-log item must provide exactly one of grams or servings' };
    }
    if (hasGrams && !isFinitePositive(rawItem.grams)) {
      return { ok: false, reason: 'meal-log item grams must be positive' };
    }
    if (hasServings && !isFinitePositive(rawItem.servings)) {
      return { ok: false, reason: 'meal-log item servings must be positive' };
    }
    items.push({
      ref: rawItem.ref,
      grams: hasGrams ? (rawItem.grams as number) : undefined,
      servings: hasServings ? (rawItem.servings as number) : undefined,
    });
  }

  if (!isPlainObject(env.data.nutrition)) {
    return { ok: false, reason: 'meal-log requires nutrition object' };
  }
  const n = env.data.nutrition;
  if (
    !isFiniteNonNegative(n.calories) ||
    !isFiniteNonNegative(n.protein_g) ||
    !isFiniteNonNegative(n.fat_g) ||
    !isFiniteNonNegative(n.carbs_g) ||
    !isFiniteNonNegative(n.fiber_g) ||
    !isFiniteNonNegative(n.sugar_g) ||
    !isPlainObject(n.micros)
  ) {
    return { ok: false, reason: 'meal-log nutrition macros must be finite non-negative numbers with micros map' };
  }

  const micros: Record<string, number> = {};
  for (const [k, v] of Object.entries(n.micros)) {
    if (!isFiniteNonNegative(v)) {
      return { ok: false, reason: `meal-log micronutrient ${k} must be a non-negative number` };
    }
    micros[k] = v;
  }

  if (typeof env.data.nutritionSource !== 'string' || !VALID_NUTRITION_SOURCES.has(env.data.nutritionSource)) {
    return { ok: false, reason: 'meal-log requires nutritionSource in computed|declared|unknown' };
  }

  let origin: MealOrigin | undefined;
  if (env.data.origin !== undefined) {
    if (!isPlainObject(env.data.origin) || (env.data.origin.app !== 'fize' && env.data.origin.app !== 'orionhealth' && env.data.origin.app !== 'gos')) {
      return { ok: false, reason: 'Invalid meal-log origin.app' };
    }
    origin = {
      app: env.data.origin.app,
      venue: typeof env.data.origin.venue === 'string' && env.data.origin.venue.trim() !== '' ? env.data.origin.venue : undefined,
      orderId: typeof env.data.origin.orderId === 'string' && env.data.origin.orderId.trim() !== '' ? env.data.origin.orderId : undefined,
    };
  }

  const nutrition: MealNutrition = {
    calories: n.calories,
    protein_g: n.protein_g,
    fat_g: n.fat_g,
    carbs_g: n.carbs_g,
    fiber_g: n.fiber_g,
    sugar_g: n.sugar_g,
    micros,
  };

  const description = items.map((i) => i.ref.split('/').pop() ?? i.ref).join(', ');
  const tags = [env.data.mealType, env.source.app];

  return {
    ok: true,
    record: {
      kind: 'meal',
      recordId: `ext:meal:${env.id}`,
      owner,
      updatedAt: Date.now(),
      at: consumedAt,
      description,
      tags,
      mealType: env.data.mealType as MealType,
      items,
      nutrition,
      nutritionSource: env.data.nutritionSource as MealLog['nutritionSource'],
      gosDataset: env.gosDataset,
      origin,
    },
  };
}

function parseDietaryProfileRecord(env: SwHealthEnvelope, owner: string): { ok: true; record: DietaryProfileRecord } | { ok: false; reason: string } {
  if (!Array.isArray(env.data.allergens) || !env.data.allergens.every((a) => typeof a === 'string')) {
    return { ok: false, reason: 'dietary-profile requires allergens string array' };
  }
  if (!Array.isArray(env.data.diets) || !env.data.diets.every((d) => typeof d === 'string')) {
    return { ok: false, reason: 'dietary-profile requires diets string array' };
  }
  if (!isPlainObject(env.data.targets)) {
    return { ok: false, reason: 'dietary-profile requires targets object' };
  }
  if (parseIsoTimestamp(env.data.expiresAt) === null) {
    return { ok: false, reason: 'dietary-profile requires valid ISO-8601 expiresAt' };
  }

  const targets: DietaryTargets = {};
  if (env.data.targets.kcalPerDay !== undefined) {
    if (!isFinitePositive(env.data.targets.kcalPerDay)) {
      return { ok: false, reason: 'dietary-profile kcalPerDay must be positive' };
    }
    targets.kcalPerDay = env.data.targets.kcalPerDay;
  }
  if (env.data.targets.proteinGPerDay !== undefined) {
    if (!isFiniteNonNegative(env.data.targets.proteinGPerDay)) {
      return { ok: false, reason: 'dietary-profile proteinGPerDay must be non-negative' };
    }
    targets.proteinGPerDay = env.data.targets.proteinGPerDay;
  }

  return {
    ok: true,
    record: {
      kind: 'dietary-profile',
      recordId: `ext:dietary:${env.id}`,
      owner,
      updatedAt: Date.now(),
      allergens: [...new Set(env.data.allergens)],
      diets: [...new Set(env.data.diets)],
      targets,
      expiresAt: env.data.expiresAt as string,
    },
  };
}

/**
 * Imports a `.swalhealth.json` file (JSON array of `swal.health/v1/*` envelopes)
 * directly into the encrypted local vault with ULID deduplication and single-subject enforcement.
 */
export async function importSwalHealthFile(
  jsonText: string,
  records: RecordsService,
  owner: string,
): Promise<EcosystemImportResult> {
  let parsed: unknown;
  try {
    parsed = JSON.parse(jsonText);
  } catch {
    return {
      imported: 0,
      skippedDuplicates: 0,
      errors: [{ index: -1, reason: 'Invalid JSON syntax' }],
      subject: null,
    };
  }

  if (!Array.isArray(parsed)) {
    return {
      imported: 0,
      skippedDuplicates: 0,
      errors: [{ index: -1, reason: '.swalhealth.json must be a top-level JSON array' }],
      subject: null,
    };
  }

  const existingWorkouts = new Set((await records.list('workout', owner)).map((r) => r.recordId));
  const existingMeals = new Set((await records.list('meal', owner)).map((r) => r.recordId));
  const existingVitals = new Set((await records.list('vital', owner)).map((r) => r.recordId));
  const existingProfiles = new Set((await records.list('dietary-profile', owner)).map((r) => r.recordId));

  let imported = 0;
  let skippedDuplicates = 0;
  const errors: EcosystemImportError[] = [];
  let batchSubject: string | null = null;

  for (let i = 0; i < parsed.length; i++) {
    const validated = validateEnvelope(parsed[i]);
    if (!validated.ok) {
      errors.push({ index: i, id: validated.id, reason: validated.reason });
      continue;
    }

    const env = validated.env;
    if (batchSubject === null) {
      batchSubject = env.subject;
    } else if (batchSubject !== env.subject) {
      errors.push({ index: i, id: env.id, reason: `Subject mismatch: expected ${batchSubject}, got ${env.subject}` });
      continue;
    }

    if (env.schema === 'swal.health/v1/workout-session') {
      const res = parseWorkoutRecord(env, owner);
      if (!res.ok) {
        errors.push({ index: i, id: env.id, reason: res.reason });
        continue;
      }
      if (existingWorkouts.has(res.record.recordId)) {
        skippedDuplicates++;
        continue;
      }
      await records.put(res.record);
      existingWorkouts.add(res.record.recordId);
      imported++;
    } else if (env.schema === 'swal.health/v1/bodyweight-log') {
      const res = parseBodyweightRecords(env, owner);
      if (!res.ok) {
        errors.push({ index: i, id: env.id, reason: res.reason });
        continue;
      }
      for (const vital of res.records) {
        if (existingVitals.has(vital.recordId)) {
          skippedDuplicates++;
          continue;
        }
        await records.put(vital);
        existingVitals.add(vital.recordId);
        imported++;
      }
    } else if (env.schema === 'swal.health/v1/meal-log') {
      const res = parseMealRecord(env, owner);
      if (!res.ok) {
        errors.push({ index: i, id: env.id, reason: res.reason });
        continue;
      }
      if (existingMeals.has(res.record.recordId)) {
        skippedDuplicates++;
        continue;
      }
      await records.put(res.record);
      existingMeals.add(res.record.recordId);
      imported++;
    } else if (env.schema === 'swal.health/v1/dietary-profile') {
      const res = parseDietaryProfileRecord(env, owner);
      if (!res.ok) {
        errors.push({ index: i, id: env.id, reason: res.reason });
        continue;
      }
      if (existingProfiles.has(res.record.recordId)) {
        skippedDuplicates++;
        continue;
      }
      await records.put(res.record);
      existingProfiles.add(res.record.recordId);
      imported++;
    } else {
      errors.push({ index: i, id: env.id, reason: `Unsupported record schema: ${env.schema}` });
    }
  }

  return { imported, skippedDuplicates, errors, subject: batchSubject };
}

/**
 * Exports a minimal-disclosure `swal.health/v1/dietary-profile` `.swalhealth.json` array
 * for BioHuman / GOS / Fi'ze. Never includes clinical conditions, medications, or vitals.
 */
export function exportDietaryProfileFile(input: ExportDietaryProfileInput): string {
  if (!SUBJECT_RE.test(input.subject)) {
    throw new Error('Invalid pseudonymous subject (expected subj_<ULID>)');
  }
  if (parseIsoTimestamp(input.expiresAt) === null) {
    throw new Error('Invalid ISO-8601 expiresAt timestamp');
  }
  if (input.targets.kcalPerDay !== undefined && !isFinitePositive(input.targets.kcalPerDay)) {
    throw new Error('kcalPerDay must be a positive finite number');
  }
  if (input.targets.proteinGPerDay !== undefined && !isFiniteNonNegative(input.targets.proteinGPerDay)) {
    throw new Error('proteinGPerDay must be a non-negative finite number');
  }

  const targets: DietaryTargets = {};
  if (input.targets.kcalPerDay !== undefined) targets.kcalPerDay = input.targets.kcalPerDay;
  if (input.targets.proteinGPerDay !== undefined) targets.proteinGPerDay = input.targets.proteinGPerDay;

  const envelope: SwHealthEnvelope = {
    schema: 'swal.health/v1/dietary-profile',
    id: generateUlid(),
    subject: input.subject,
    createdAt: new Date().toISOString(),
    source: {
      app: 'orionhealth',
      version: input.appVersion ?? '0.11.0',
    },
    data: {
      allergens: [...new Set(input.allergens)],
      diets: [...new Set(input.diets)],
      targets,
      expiresAt: input.expiresAt,
    },
  };

  return JSON.stringify([envelope], null, 2);
}
