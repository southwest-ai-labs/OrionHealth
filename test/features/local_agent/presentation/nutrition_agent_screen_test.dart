import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_contract/health_contract.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/agent_brief_builder.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/nutrition_energy_engine.dart';
import 'package:orionhealth_health/features/local_agent/presentation/pages/nutrition_agent_screen.dart';

void main() {
  const defaultProfile = MetabolicProfile(
    weightKg: 75,
    heightCm: 175,
    ageYears: 32,
    sex: BiologicalSex.male,
    activityLevel: ActivityLevel.moderate,
  );

  group('NutritionAgentScreen', () {
    testWidgets('renders 28 GOS staples and logs a computed meal updating L0 cards', (
      tester,
    ) async {
      MealLog? loggedMeal;

      await tester.pumpWidget(
        MaterialApp(
          home: NutritionAgentScreen(
            date: '2026-12-29',
            profile: defaultProfile,
            onMealLogged: (meal) => loggedMeal = meal,
          ),
        ),
      );

      expect(find.textContaining('28 básicos USDA FDC'), findsOneWidget);
      expect(find.text('Balance energético y proteico del día'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('grams_input')), '150');
      await tester.tap(find.byKey(const Key('save_gos_meal_btn')));
      await tester.pumpAndSettle();

      expect(loggedMeal, isNotNull);
      expect(loggedMeal!.nutritionSource, 'computed');
      expect(loggedMeal!.items.first.ref, 'gos:ingredient:proteins/huevo');
      expect(loggedMeal!.nutrition.calories, 215);
      expect(loggedMeal!.nutrition.proteinG, closeTo(18.9, 0.1));
      expect(find.textContaining('215 kcal'), findsOneWidget);
    });

    testWidgets('short-circuits red flags and exports zero-PHI dietary context without CKD diagnosis', (
      tester,
    ) async {
      ZeroPhiDietaryContext? exported;

      await tester.pumpWidget(
        MaterialApp(
          home: NutritionAgentScreen(
            date: '2026-12-29',
            profile: defaultProfile,
            initialMealNotes: const ['Dolor de pecho fuerte'],
            conditions: const [
              ClinicalConditionInput(
                name: 'Enfermedad renal crónica estadio 3',
                icd10: 'N18.3',
              ),
            ],
            onExportDietaryProfile: (ctx) => exported = ctx,
          ),
        ),
      );

      expect(find.text('Alerta prioritaria de triaje clínico'), findsOneWidget);
      expect(
        find.text('Opciones verificadas de la canasta base GOS (offline)'),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('export_zero_phi_profile_btn')));
      await tester.pumpAndSettle();

      expect(exported, isNotNull);
      expect(exported!.requiresClinicalSupervision, isTrue);
      final serialized = exported!.toJson().toString();
      expect(serialized.contains('N18.3'), isFalse);
      expect(serialized.toLowerCase().contains('renal'), isFalse);
    });
  });
}
