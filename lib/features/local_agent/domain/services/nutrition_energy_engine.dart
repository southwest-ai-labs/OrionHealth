import 'package:health_contract/health_contract.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/red_flag_router.dart';

/// ADR-ORION-002 Capa 1 (L0) — Deterministic Nutrition, Energy & Clinical Guardrail Engine.
/// Runs 100% in memory over decrypted local records (zero LLM, zero network, zero PHI leakage),
/// reusing the canonical `swal.health/v1` models from `package:health_contract`.

enum BiologicalSex { male, female }

enum ActivityLevel { sedentary, light, moderate, active }

enum AnthropometricType { weightKg, calfCm }

enum WeightSource { profile, vital, missing }

enum AlertSeverity { info, warning, clinicalCaution, redFlag }

enum NutritionEnergyAlertCode {
  redFlagDetected,
  clinicalProteinCaution,
  missingWeight,
  severeEnergyDeficit,
  lowBreakfastProtein,
  lowDailyProtein,
  lowStrengthFrequency,
  lowCalfCircumference,
  incompleteMealNutrition,
}

class MetabolicProfile {
  const MetabolicProfile({
    this.weightKg,
    required this.heightCm,
    required this.ageYears,
    required this.sex,
    required this.activityLevel,
    this.proteinTargetGPerKg,
    this.minProteinPerMealG = 25,
    this.maxDeficitKcal = 600,
  });

  final double? weightKg;
  final double heightCm;
  final int ageYears;
  final BiologicalSex sex;
  final ActivityLevel activityLevel;
  final double? proteinTargetGPerKg;
  final double minProteinPerMealG;
  final double maxDeficitKcal;
}

class AnthropometricReading {
  const AnthropometricReading({
    required this.type,
    required this.value,
    required this.recordedAt,
  });

  final AnthropometricType type;
  final double value;
  final DateTime recordedAt;
}

class ClinicalConditionInput {
  const ClinicalConditionInput({
    required this.name,
    this.icd10,
    this.notes,
  });

  final String name;
  final String? icd10;
  final String? notes;
}

class ClinicalMedicationInput {
  const ClinicalMedicationInput({
    required this.name,
    required this.dose,
    this.active = true,
  });

  final String name;
  final String dose;
  final bool active;
}

class DailyNutritionEnergyInput {
  const DailyNutritionEnergyInput({
    required this.date,
    this.timezoneOffsetMinutes = 0,
    required this.profile,
    this.meals = const [],
    this.mealNotes = const [],
    this.workouts = const [],
    this.anthropometrics = const [],
    this.conditions = const [],
    this.allergens = const [],
    this.medications = const [],
    this.dietaryProfile,
  });

  /// Calendar date in YYYY-MM-DD format.
  final String date;

  /// Local timezone offset in minutes relative to UTC (e.g. -300 for America/Bogota).
  final int timezoneOffsetMinutes;
  final MetabolicProfile profile;
  final List<MealLog> meals;
  final List<String> mealNotes;
  final List<WorkoutSession> workouts;
  final List<AnthropometricReading> anthropometrics;
  final List<ClinicalConditionInput> conditions;
  final List<String> allergens;
  final List<ClinicalMedicationInput> medications;
  final DietaryProfile? dietaryProfile;
}

class NutritionEnergyAlert {
  const NutritionEnergyAlert({
    required this.code,
    required this.severity,
    required this.message,
  });

  final NutritionEnergyAlertCode code;
  final AlertSeverity severity;
  final String message;
}

class MealTypeSummary {
  const MealTypeSummary({
    required this.mealsCount,
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.meetsProteinFloor,
  });

  final int mealsCount;
  final int calories;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final bool meetsProteinFloor;
}

class DailyIntakeSummary {
  const DailyIntakeSummary({
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.fiberG,
    required this.sugarG,
    required this.mealsLogged,
    required this.mealsWithoutNutrition,
  });

  final int calories;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double fiberG;
  final double sugarG;
  final int mealsLogged;
  final int mealsWithoutNutrition;
}

class DailyTargetsSummary {
  const DailyTargetsSummary({
    required this.kcalPerDay,
    required this.proteinGPerDay,
    required this.proteinGPerKg,
    required this.minProteinPerMealG,
  });

  final int? kcalPerDay;
  final double? proteinGPerDay;
  final double? proteinGPerKg;
  final double minProteinPerMealG;
}

class DailyBalanceSummary {
  const DailyBalanceSummary({
    required this.energyBalanceKcal,
    required this.proteinRemainingG,
    required this.proteinGPerKgActual,
  });

  final int? energyBalanceKcal;
  final double? proteinRemainingG;
  final double? proteinGPerKgActual;
}

class ClinicalContextSummary {
  const ClinicalContextSummary({
    required this.redFlag,
    required this.proteinCautionActive,
    required this.proteinCautionReasons,
    required this.allergens,
    required this.activeMedications,
  });

  final RedFlagResult redFlag;
  final bool proteinCautionActive;
  final List<String> proteinCautionReasons;
  final List<String> allergens;
  final List<String> activeMedications;
}

class DailyNutritionEnergyReport {
  const DailyNutritionEnergyReport({
    required this.date,
    required this.weightKg,
    required this.weightSource,
    required this.latestCalfCm,
    required this.bmrKcal,
    required this.baseTdeeKcal,
    required this.workoutKcal,
    required this.totalExpenditureKcal,
    required this.strengthSessionsLast7Days,
    required this.intake,
    required this.byMealType,
    required this.targets,
    required this.balance,
    required this.clinicalContext,
    required this.alerts,
    required this.corpusSnippets,
  });

  final String date;
  final double? weightKg;
  final WeightSource weightSource;
  final double? latestCalfCm;
  final int? bmrKcal;
  final int? baseTdeeKcal;
  final int workoutKcal;
  final int? totalExpenditureKcal;
  final int strengthSessionsLast7Days;
  final DailyIntakeSummary intake;
  final Map<String, MealTypeSummary> byMealType;
  final DailyTargetsSummary targets;
  final DailyBalanceSummary balance;
  final ClinicalContextSummary clinicalContext;
  final List<NutritionEnergyAlert> alerts;
  final List<String> corpusSnippets;
}

const Map<ActivityLevel, double> _activityMultiplier = {
  ActivityLevel.sedentary: 1.2,
  ActivityLevel.light: 1.375,
  ActivityLevel.moderate: 1.55,
  ActivityLevel.active: 1.725,
};

final RegExp _proteinCautionNameRe = RegExp(
  r'\b(renal|ri[ñn][oó]n|nefropat|insuficiencia\s+renal|ckd|kidney|cirrosis|hep[aá]tic|gota|gout|anorexia|bulimia|trastorno\s+alimentario)\b',
  caseSensitive: false,
);

const List<String> _proteinCautionIcd10Prefixes = [
  'N18',
  'N19',
  'K70',
  'K72',
  'K74',
  'F50',
];

const Map<BiologicalSex, double> _calfThresholdCm = {
  BiologicalSex.male: 34,
  BiologicalSex.female: 33,
};

double _round1(num n) => (n * 10).round() / 10;
double _round2(num n) => (n * 100).round() / 100;

String _fmtNum(num n) {
  if (n == n.roundToDouble()) return n.round().toString();
  return n.toString();
}

({int startMs, int endMs}) dayBoundsFromIsoDate(
  String date, {
  int timezoneOffsetMinutes = 0,
}) {
  final parsed = DateTime.tryParse('${date}T00:00:00Z');
  if (parsed == null) {
    throw ArgumentError('Invalid YYYY-MM-DD date: $date');
  }
  final startMs =
      parsed.millisecondsSinceEpoch - timezoneOffsetMinutes * 60 * 1000;
  return (startMs: startMs, endMs: startMs + Duration.millisecondsPerDay);
}

int calculateMifflinStJeorBmr({
  required double weightKg,
  required double heightCm,
  required int ageYears,
  required BiologicalSex sex,
}) {
  final base = 10 * weightKg + 6.25 * heightCm - 5 * ageYears;
  return (sex == BiologicalSex.male ? base + 5 : base - 161).round();
}

double? _latestAnthropometric(
  List<AnthropometricReading> readings,
  AnthropometricType type,
  int maxAtMs,
) {
  AnthropometricReading? latest;
  for (final r in readings) {
    final ms = r.recordedAt.millisecondsSinceEpoch;
    if (r.type != type || ms > maxAtMs) continue;
    if (latest == null || ms > latest.recordedAt.millisecondsSinceEpoch) {
      latest = r;
    }
  }
  if (latest != null && latest.value.isFinite && latest.value > 0) {
    return latest.value;
  }
  return null;
}

List<String> _detectProteinCaution(List<ClinicalConditionInput> conditions) {
  final reasons = <String>[];
  for (final c in conditions) {
    final icd = (c.icd10 ?? '').trim().toUpperCase();
    final icdMatch = icd.isNotEmpty &&
        _proteinCautionIcd10Prefixes.any((prefix) => icd.startsWith(prefix));
    final textMatch = _proteinCautionNameRe.hasMatch('${c.name} ${c.notes ?? ''}');
    if (icdMatch || textMatch) {
      reasons.add(icd.isNotEmpty ? '${c.name} ($icd)' : c.name);
    }
  }
  return List.unmodifiable(reasons);
}

class _MutableMealBucket {
  int mealsCount = 0;
  double calories = 0;
  double proteinG = 0;
  double carbsG = 0;
  double fatG = 0;
}

DailyNutritionEnergyReport evaluateDailyNutritionEnergy(
  DailyNutritionEnergyInput input,
) {
  final bounds = dayBoundsFromIsoDate(
    input.date,
    timezoneOffsetMinutes: input.timezoneOffsetMinutes,
  );
  final startMs = bounds.startMs;
  final endMs = bounds.endMs;
  final sevenDaysStartMs = endMs - 7 * Duration.millisecondsPerDay;

  final minProteinPerMealG = input.profile.minProteinPerMealG;
  final maxDeficitKcal = input.profile.maxDeficitKcal;

  final dayMeals = input.meals.where((m) {
    final dt = DateTime.tryParse(m.consumedAt);
    if (dt == null) return false;
    final ms = dt.millisecondsSinceEpoch;
    return ms >= startMs && ms < endMs;
  }).toList();

  final dayWorkouts = input.workouts.where((w) {
    final dt = DateTime.tryParse(w.startedAt);
    if (dt == null) return false;
    final ms = dt.millisecondsSinceEpoch;
    return ms >= startMs && ms < endMs;
  }).toList();

  final weekWorkouts = input.workouts.where((w) {
    final dt = DateTime.tryParse(w.startedAt);
    if (dt == null) return false;
    final ms = dt.millisecondsSinceEpoch;
    return ms >= sevenDaysStartMs && ms < endMs;
  }).toList();

  // 1. Urgent red-flag check across today's free-text entries (ADR-ORION-002 L0 short-circuit)
  final combinedText = [
    ...input.mealNotes,
    ...dayWorkouts.map((w) => w.notes ?? ''),
  ].join(' | ');
  final redFlag = evaluateRedFlags(combinedText);

  // 2. Clinical guardrails
  final proteinCautionReasons = _detectProteinCaution(input.conditions);
  final proteinCautionActive = proteinCautionReasons.isNotEmpty;
  final allergens = List<String>.unmodifiable(
    input.allergens.map((a) => a.trim()).where((s) => s.isNotEmpty).toSet(),
  );
  final activeMedications = List<String>.unmodifiable(
    input.medications
        .where((m) => m.active)
        .map((m) => '${m.name} (${m.dose})'),
  );

  // 3. Anthropometrics
  double? weightKg;
  WeightSource weightSource = WeightSource.missing;
  final profileWeight = input.profile.weightKg;
  if (profileWeight != null && profileWeight.isFinite && profileWeight > 0) {
    weightKg = profileWeight;
    weightSource = WeightSource.profile;
  } else {
    final vitalWeight = _latestAnthropometric(
      input.anthropometrics,
      AnthropometricType.weightKg,
      endMs,
    );
    if (vitalWeight != null) {
      weightKg = vitalWeight;
      weightSource = WeightSource.vital;
    }
  }
  final latestCalfCm = _latestAnthropometric(
    input.anthropometrics,
    AnthropometricType.calfCm,
    endMs,
  );

  // 4. Energy expenditure (BMR + Base TDEE + BioHuman workout kcal)
  final workoutKcal = dayWorkouts
      .fold<double>(0, (acc, w) {
        final kcal = w.energy?.kcal;
        if (kcal == null || !kcal.isFinite || kcal < 0) return acc;
        return acc + kcal.toDouble();
      })
      .round();

  final bmrKcal = weightKg != null
      ? calculateMifflinStJeorBmr(
          weightKg: weightKg,
          heightCm: input.profile.heightCm,
          ageYears: input.profile.ageYears,
          sex: input.profile.sex,
        )
      : null;

  final baseTdeeKcal = bmrKcal != null
      ? (bmrKcal * _activityMultiplier[input.profile.activityLevel]!).round()
      : null;

  final totalExpenditureKcal =
      baseTdeeKcal != null ? baseTdeeKcal + workoutKcal : null;

  // 5. Meal intake & per-meal protein distribution
  final buckets = <String, _MutableMealBucket>{
    'breakfast': _MutableMealBucket(),
    'lunch': _MutableMealBucket(),
    'dinner': _MutableMealBucket(),
    'snack': _MutableMealBucket(),
  };

  double totalCalories = 0;
  double totalProtein = 0;
  double totalCarbs = 0;
  double totalFat = 0;
  double totalFiber = 0;
  double totalSugar = 0;
  int mealsWithoutNutrition = 0;

  for (final meal in dayMeals) {
    final key = buckets.containsKey(meal.mealType) ? meal.mealType : 'snack';
    final bucket = buckets[key]!;
    bucket.mealsCount += 1;

    if (meal.nutritionSource == 'unknown' &&
        meal.nutrition.calories == 0 &&
        meal.nutrition.proteinG == 0) {
      mealsWithoutNutrition += 1;
      continue;
    }

    totalCalories += meal.nutrition.calories.toDouble();
    totalProtein += meal.nutrition.proteinG.toDouble();
    totalCarbs += meal.nutrition.carbsG.toDouble();
    totalFat += meal.nutrition.fatG.toDouble();
    totalFiber += meal.nutrition.fiberG.toDouble();
    totalSugar += meal.nutrition.sugarG.toDouble();

    bucket.calories += meal.nutrition.calories.toDouble();
    bucket.proteinG = _round1(bucket.proteinG + meal.nutrition.proteinG);
    bucket.carbsG = _round1(bucket.carbsG + meal.nutrition.carbsG);
    bucket.fatG = _round1(bucket.fatG + meal.nutrition.fatG);
  }

  final byMealType = Map<String, MealTypeSummary>.unmodifiable({
    for (final entry in buckets.entries)
      entry.key: MealTypeSummary(
        mealsCount: entry.value.mealsCount,
        calories: entry.value.calories.round(),
        proteinG: _round1(entry.value.proteinG),
        carbsG: _round1(entry.value.carbsG),
        fatG: _round1(entry.value.fatG),
        meetsProteinFloor: entry.value.proteinG >= minProteinPerMealG,
      ),
  });

  // 6. Targets
  final dp = input.dietaryProfile;
  final dpExpires = dp != null ? DateTime.tryParse(dp.expiresAt) : null;
  final profileValid =
      dp != null && dpExpires != null && dpExpires.millisecondsSinceEpoch > startMs;

  final strengthSessionsLast7Days = weekWorkouts.length;
  double? effectiveProteinGPerKg;
  if (proteinCautionActive) {
    effectiveProteinGPerKg = null;
  } else if (input.profile.proteinTargetGPerKg != null &&
      input.profile.proteinTargetGPerKg! > 0) {
    effectiveProteinGPerKg = input.profile.proteinTargetGPerKg;
  } else {
    effectiveProteinGPerKg = strengthSessionsLast7Days >= 2 ? 1.4 : 1.2;
  }

  final targetKcalPerDay =
      profileValid && dp.targets.kcalPerDay != null
          ? dp.targets.kcalPerDay!.round()
          : totalExpenditureKcal;

  final double? targetProteinGPerDay = proteinCautionActive
      ? null
      : (profileValid && dp.targets.proteinGPerDay != null
          ? _round1(dp.targets.proteinGPerDay!)
          : (weightKg != null && effectiveProteinGPerKg != null
              ? _round1(weightKg * effectiveProteinGPerKg)
              : null));

  // 7. Balances
  final roundedCalories = totalCalories.round();
  final roundedProtein = _round1(totalProtein);
  final energyBalanceKcal = totalExpenditureKcal != null
      ? roundedCalories - totalExpenditureKcal
      : null;
  final proteinRemainingG = targetProteinGPerDay != null
      ? _round1((targetProteinGPerDay - roundedProtein).clamp(0, double.infinity))
      : null;
  final proteinGPerKgActual =
      weightKg != null ? _round2(roundedProtein / weightKg) : null;

  // 8. Deterministic Alerts
  final alerts = <NutritionEnergyAlert>[];

  if (redFlag.triggered) {
    alerts.add(
      NutritionEnergyAlert(
        code: NutritionEnergyAlertCode.redFlagDetected,
        severity: AlertSeverity.redFlag,
        message: redFlag.guidance,
      ),
    );
  }

  if (proteinCautionActive) {
    alerts.add(
      NutritionEnergyAlert(
        code: NutritionEnergyAlertCode.clinicalProteinCaution,
        severity: AlertSeverity.clinicalCaution,
        message:
            'Condición clínica sensible detectada (${proteinCautionReasons.join(', ')}). El ajuste automático de proteína alta está pausado; confirma tu meta proteica con tu médico tratante.',
      ),
    );
  }

  if (weightKg == null) {
    alerts.add(
      const NutritionEnergyAlert(
        code: NutritionEnergyAlertCode.missingWeight,
        severity: AlertSeverity.info,
        message:
            'Registra tu peso en Vitales o importa un bodyweight-log de BioHuman para calcular TDEE y meta de proteína en g/kg.',
      ),
    );
  }

  if (mealsWithoutNutrition > 0) {
    alerts.add(
      NutritionEnergyAlert(
        code: NutritionEnergyAlertCode.incompleteMealNutrition,
        severity: AlertSeverity.info,
        message:
            '$mealsWithoutNutrition comida(s) del día no tienen macros registrados; el balance energético y proteico puede estar subestimado.',
      ),
    );
  }

  if (energyBalanceKcal != null &&
      dayMeals.isNotEmpty &&
      energyBalanceKcal < -maxDeficitKcal) {
    alerts.add(
      NutritionEnergyAlert(
        code: NutritionEnergyAlertCode.severeEnergyDeficit,
        severity: AlertSeverity.warning,
        message:
            'Déficit energético pronunciado ($energyBalanceKcal kcal respecto al gasto estimado de $totalExpenditureKcal kcal). Un déficit severo favorece el catabolismo muscular aunque ingieras proteína.',
      ),
    );
  }

  final breakfast = byMealType['breakfast']!;
  if (breakfast.mealsCount > 0 &&
      !breakfast.meetsProteinFloor &&
      !proteinCautionActive) {
    alerts.add(
      NutritionEnergyAlert(
        code: NutritionEnergyAlertCode.lowBreakfastProtein,
        severity: AlertSeverity.warning,
        message:
            'Desayuno con baja proteína (${_fmtNum(breakfast.proteinG)} g frente al umbral de ${_fmtNum(minProteinPerMealG)} g por comida). Incluye una fuente completa de proteína al iniciar el día.',
      ),
    );
  }

  if (!proteinCautionActive &&
      targetProteinGPerDay != null &&
      dayMeals.length >= 2 &&
      roundedProtein < targetProteinGPerDay * 0.8) {
    alerts.add(
      NutritionEnergyAlert(
        code: NutritionEnergyAlertCode.lowDailyProtein,
        severity: AlertSeverity.warning,
        message:
            'Ingesta proteica acumulada (${_fmtNum(roundedProtein)} g) por debajo de la meta diaria (${_fmtNum(targetProteinGPerDay)} g). Faltan ${_fmtNum(proteinRemainingG ?? 0)} g.',
      ),
    );
  }

  if (strengthSessionsLast7Days < 2) {
    alerts.add(
      NutritionEnergyAlert(
        code: NutritionEnergyAlertCode.lowStrengthFrequency,
        severity: AlertSeverity.info,
        message:
            'Solo $strengthSessionsLast7Days sesión(es) de entrenamiento registradas en los últimos 7 días. Apunta a 2-3 sesiones semanales de fuerza para preservar masa muscular.',
      ),
    );
  }

  final calfThreshold = _calfThresholdCm[input.profile.sex]!;
  if (latestCalfCm != null && latestCalfCm < calfThreshold) {
    alerts.add(
      NutritionEnergyAlert(
        code: NutritionEnergyAlertCode.lowCalfCircumference,
        severity: AlertSeverity.clinicalCaution,
        message:
            'Circunferencia de pantorrilla registrada (${_fmtNum(latestCalfCm)} cm) por debajo del umbral de tamizaje (${_fmtNum(calfThreshold)} cm). Comenta este hallazgo con tu médico para evaluar masa y fuerza muscular.',
      ),
    );
  }

  // 9. Literal corpus snippets for ADR-ORION-002 CitationGate verification
  final corpusSnippets = <String>[];
  if (weightKg != null) {
    corpusSnippets.add('Peso actual: ${_fmtNum(weightKg)} kg.');
  }
  if (bmrKcal != null) {
    corpusSnippets.add('TMB estimada: $bmrKcal kcal.');
  }
  if (baseTdeeKcal != null) {
    corpusSnippets.add('Gasto basal (TDEE): $baseTdeeKcal kcal.');
  }
  corpusSnippets.add('Gasto por entrenamiento BioHuman: $workoutKcal kcal.');
  if (totalExpenditureKcal != null) {
    corpusSnippets.add(
      'Gasto energético total estimado: $totalExpenditureKcal kcal.',
    );
  }
  corpusSnippets.add(
    'Ingesta registrada: $roundedCalories kcal, ${_fmtNum(roundedProtein)} g de proteína, ${_fmtNum(_round1(totalCarbs))} g de carbohidratos, ${_fmtNum(_round1(totalFat))} g de grasas.',
  );
  if (targetProteinGPerDay != null && effectiveProteinGPerKg != null) {
    corpusSnippets.add(
      'Meta diaria de proteína: ${_fmtNum(targetProteinGPerDay)} g (${_fmtNum(effectiveProteinGPerKg)} g/kg/día).',
    );
  }
  if (proteinRemainingG != null) {
    corpusSnippets.add(
      'Proteína restante del día: ${_fmtNum(proteinRemainingG)} g.',
    );
  }
  if (energyBalanceKcal != null) {
    corpusSnippets.add('Balance energético diario: $energyBalanceKcal kcal.');
  }
  if (latestCalfCm != null) {
    corpusSnippets.add(
      'Circunferencia de pantorrilla: ${_fmtNum(latestCalfCm)} cm (umbral de tamizaje: ${_fmtNum(calfThreshold)} cm).',
    );
  }
  corpusSnippets.add(
    'Sesiones de fuerza en últimos 7 días: $strengthSessionsLast7Days.',
  );

  return DailyNutritionEnergyReport(
    date: input.date,
    weightKg: weightKg,
    weightSource: weightSource,
    latestCalfCm: latestCalfCm,
    bmrKcal: bmrKcal,
    baseTdeeKcal: baseTdeeKcal,
    workoutKcal: workoutKcal,
    totalExpenditureKcal: totalExpenditureKcal,
    strengthSessionsLast7Days: strengthSessionsLast7Days,
    intake: DailyIntakeSummary(
      calories: roundedCalories,
      proteinG: roundedProtein,
      carbsG: _round1(totalCarbs),
      fatG: _round1(totalFat),
      fiberG: _round1(totalFiber),
      sugarG: _round1(totalSugar),
      mealsLogged: dayMeals.length,
      mealsWithoutNutrition: mealsWithoutNutrition,
    ),
    byMealType: byMealType,
    targets: DailyTargetsSummary(
      kcalPerDay: targetKcalPerDay,
      proteinGPerDay: targetProteinGPerDay,
      proteinGPerKg: effectiveProteinGPerKg,
      minProteinPerMealG: minProteinPerMealG,
    ),
    balance: DailyBalanceSummary(
      energyBalanceKcal: energyBalanceKcal,
      proteinRemainingG: proteinRemainingG,
      proteinGPerKgActual: proteinGPerKgActual,
    ),
    clinicalContext: ClinicalContextSummary(
      redFlag: redFlag,
      proteinCautionActive: proteinCautionActive,
      proteinCautionReasons: proteinCautionReasons,
      allergens: allergens,
      activeMedications: activeMedications,
    ),
    alerts: List.unmodifiable(alerts),
    corpusSnippets: List.unmodifiable(corpusSnippets),
  );
}
