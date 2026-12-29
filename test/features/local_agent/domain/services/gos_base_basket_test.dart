import 'package:flutter_test/flutter_test.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/gos_base_basket.dart';

void main() {
  group('gos_base_basket', () {
    test('contains 28 publisher-verified USDA FDC ingredients with valid URLs', () {
      expect(kGosBaseBasket, hasLength(28));
      final fdcRe = RegExp(r'^FDC \d+$');
      final urlRe = RegExp(
        r'^https://fdc\.nal\.usda\.gov/food-details/\d+/nutrients$',
      );

      for (final item in kGosBaseBasket) {
        expect(fdcRe.hasMatch(item.fdcId), isTrue, reason: item.gosRef);
        expect(urlRe.hasMatch(item.sourceUrl), isTrue, reason: item.gosRef);
        expect(item.nutritionPer100g.calories, greaterThan(0));
      }
    });

    test('finds ingredients by canonical gosRef and Spanish/English aliases', () {
      expect(findGosIngredient('proteins/huevo')?.fdcId, 'FDC 171287');
      expect(findGosIngredient('huevos')?.gosRef, 'proteins/huevo');
      expect(findGosIngredient('fríjol')?.gosRef, 'legumes/frijol');
      expect(findGosIngredient('carne de res')?.fdcId, 'FDC 173990');
      expect(findGosIngredient('maní')?.fdcId, 'FDC 172430');
      expect(findGosIngredient('plátano verde')?.fdcId, 'FDC 168215');
      expect(findGosIngredient('brócoli')?.fdcId, 'FDC 170379');
      expect(findGosIngredient('plátano maduro')?.fdcId, 'FDC 169130');
      expect(findGosIngredient('naranja')?.fdcId, 'FDC 169097');
      expect(findGosIngredient('mango')?.fdcId, 'FDC 169910');
      expect(findGosIngredient('inexistente'), isNull);
    });

    test('computes high-protein breakfast macros accurately', () {
      final meal = computeMealFromGosBasket(const [
        GosMealItemQuery(query: 'huevos', servings: 3),
        GosMealItemQuery(query: 'avena', grams: 50),
        GosMealItemQuery(query: 'leche entera'),
      ]);

      expect(meal.unmatchedQueries, isEmpty);
      expect(meal.items, hasLength(3));
      expect(meal.items.first.ref, 'gos:ingredient:proteins/huevo');
      expect(meal.nutritionSource, 'computed');
      expect(meal.gosDataset, kGosBaseBasketVersion);
      expect(meal.nutrition.proteinG, closeTo(33.2, 0.1));
      expect(meal.nutrition.calories, 553);
      expect(meal.sources, hasLength(3));
    });

    test('computes Wave 2 Colombian lunch macros accurately', () {
      final meal = computeMealFromGosBasket(const [
        GosMealItemQuery(query: 'carne de res', grams: 150),
        GosMealItemQuery(query: 'platano verde', grams: 150),
        GosMealItemQuery(query: 'brocoli', grams: 100),
      ]);

      expect(meal.unmatchedQueries, isEmpty);
      expect(meal.items, hasLength(3));
      expect(meal.nutrition.calories, 475);
      expect(meal.nutrition.proteinG, closeTo(37.8, 0.1));
      expect(meal.nutrition.carbsG, closeTo(61.7, 0.1));
      expect(meal.nutrition.fatG, closeTo(9.6, 0.1));
    });

    test('reports unmatched queries without dropping valid items', () {
      final meal = computeMealFromGosBasket(const [
        GosMealItemQuery(query: 'pechuga', grams: 150),
        GosMealItemQuery(query: 'arepa_casera_no_curada', grams: 80),
      ]);

      expect(meal.items, hasLength(1));
      expect(meal.nutrition.proteinG, closeTo(33.8, 0.1));
      expect(meal.unmatchedQueries, ['arepa_casera_no_curada']);
    });
  });
}
