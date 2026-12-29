import 'package:flutter_test/flutter_test.dart';
import 'package:health_contract/health_contract.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/citation_gate.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/nutrition_energy_engine.dart';

MealLog _meal({
  required String consumedAt,
  required String mealType,
  required num calories,
  required num proteinG,
  num carbsG = 30,
  num fatG = 10,
  String nutritionSource = 'computed',
}) {
  return MealLog(
    consumedAt: consumedAt,
    mealType: mealType,
    items: const [MealItem(ref: 'gos:ingredient/huevo', grams: 150)],
    nutrition: Nutrition(
      calories: calories,
      proteinG: proteinG,
      fatG: fatG,
      carbsG: carbsG,
      fiberG: 5,
      sugarG: 3,
      micros: const {},
    ),
    nutritionSource: nutritionSource,
    origin: const MealOrigin(app: 'orionhealth'),
  );
}

WorkoutSession _workout({
  required String startedAt,
  required String endedAt,
  num kcal = 300,
  String? notes,
}) {
  return WorkoutSession(
    startedAt: startedAt,
    endedAt: endedAt,
    exercises: [
      WorkoutExercise(
        ref: 'wg:barbell-squat',
        sets: [ExerciseSet(reps: 8, weightKg: 60)],
      ),
    ],
    energy: WorkoutEnergy(kcal: kcal, method: 'met-estimate'),
    notes: notes,
  );
}

void main() {
  const baseProfile = MetabolicProfile(
    weightKg: 70,
    heightCm: 175,
    ageYears: 32,
    sex: BiologicalSex.male,
    activityLevel: ActivityLevel.sedentary,
  );

  group('NutritionEnergyEngine (ADR-ORION-002 L0)', () {
    test('computes Mifflin-St Jeor TDEE + BioHuman workouts and grounded snippets', () {
      final report = evaluateDailyNutritionEnergy(
        DailyNutritionEnergyInput(
          date: '2026-12-28',
          timezoneOffsetMinutes: -300,
          profile: baseProfile,
          meals: [
            _meal(
              consumedAt: '2026-12-28T08:00:00-05:00',
              mealType: 'breakfast',
              calories: 550,
              proteinG: 33,
            ),
            _meal(
              consumedAt: '2026-12-28T13:00:00-05:00',
              mealType: 'lunch',
              calories: 750,
              proteinG: 42,
            ),
            _meal(
              consumedAt: '2026-12-28T19:30:00-05:00',
              mealType: 'dinner',
              calories: 650,
              proteinG: 30,
            ),
          ],
          workouts: [
            _workout(
              startedAt: '2026-12-28T17:00:00-05:00',
              endedAt: '2026-12-28T18:00:00-05:00',
              kcal: 320,
            ),
            _workout(
              startedAt: '2026-12-25T17:00:00-05:00',
              endedAt: '2026-12-25T18:00:00-05:00',
              kcal: 280,
            ),
          ],
        ),
      );

      // BMR = 10*70 + 6.25*175 - 5*32 + 5 = 1638.75 -> 1639
      // baseTDEE = round(1639 * 1.2) = 1967; total = 1967 + 320 = 2287
      expect(report.bmrKcal, 1639);
      expect(report.baseTdeeKcal, 1967);
      expect(report.workoutKcal, 320);
      expect(report.totalExpenditureKcal, 2287);
      expect(report.strengthSessionsLast7Days, 2);
      expect(report.targets.proteinGPerKg, 1.4);
      expect(report.targets.proteinGPerDay, 98);
      expect(report.intake.proteinG, 105);
      expect(report.byMealType['breakfast']!.meetsProteinFloor, isTrue);

      final gate = verifyCitations(
        'Gasto energético total estimado: 2287 kcal. Meta diaria de proteína: 98 g (1.4 g/kg/día).',
        report.corpusSnippets,
      );
      expect(gate.ok, isTrue);
    });

    test('flags low breakfast protein, severe deficit and low strength frequency', () {
      final report = evaluateDailyNutritionEnergy(
        DailyNutritionEnergyInput(
          date: '2026-12-28',
          timezoneOffsetMinutes: -300,
          profile: baseProfile,
          meals: [
            _meal(
              consumedAt: '2026-12-28T07:30:00-05:00',
              mealType: 'breakfast',
              calories: 250,
              proteinG: 8,
            ),
          ],
        ),
      );

      final codes = report.alerts.map((a) => a.code).toSet();
      expect(
        codes,
        containsAll([
          NutritionEnergyAlertCode.lowBreakfastProtein,
          NutritionEnergyAlertCode.severeEnergyDeficit,
          NutritionEnergyAlertCode.lowStrengthFrequency,
        ]),
      );
    });

    test('activates clinical protein caution on CKD (N18.3) and suppresses auto high-protein target', () {
      final report = evaluateDailyNutritionEnergy(
        DailyNutritionEnergyInput(
          date: '2026-12-28',
          timezoneOffsetMinutes: -300,
          profile: baseProfile,
          conditions: const [
            ClinicalConditionInput(
              name: 'Enfermedad renal crónica',
              icd10: 'N18.3',
            ),
          ],
          meals: [
            _meal(
              consumedAt: '2026-12-28T08:00:00-05:00',
              mealType: 'breakfast',
              calories: 300,
              proteinG: 12,
            ),
          ],
        ),
      );

      expect(report.clinicalContext.proteinCautionActive, isTrue);
      expect(report.targets.proteinGPerDay, isNull);
      expect(
        report.alerts.any(
          (a) => a.code == NutritionEnergyAlertCode.clinicalProteinCaution,
        ),
        isTrue,
      );
      expect(
        report.alerts.any(
          (a) => a.code == NutritionEnergyAlertCode.lowBreakfastProtein,
        ),
        isFalse,
      );
    });

    test('detects low calf circumference and red-flag short-circuit', () {
      final report = evaluateDailyNutritionEnergy(
        DailyNutritionEnergyInput(
          date: '2026-12-28',
          timezoneOffsetMinutes: -300,
          profile: baseProfile,
          anthropometrics: [
            AnthropometricReading(
              type: AnthropometricType.calfCm,
              value: 32.5,
              recordedAt: DateTime.parse('2026-12-28T09:00:00-05:00'),
            ),
          ],
          workouts: [
            _workout(
              startedAt: '2026-12-28T10:00:00-05:00',
              endedAt: '2026-12-28T10:30:00-05:00',
              notes: 'Tuve dolor de pecho al terminar la serie',
            ),
          ],
        ),
      );

      expect(report.latestCalfCm, 32.5);
      expect(report.clinicalContext.redFlag.triggered, isTrue);
      final codes = report.alerts.map((a) => a.code).toSet();
      expect(
        codes,
        containsAll([
          NutritionEnergyAlertCode.lowCalfCircumference,
          NutritionEnergyAlertCode.redFlagDetected,
        ]),
      );
    });
  });
}
