import 'package:health_contract/health_contract.dart';

/// GOS Curated Base Basket (Offline Local Index for OrionHealth Flutter).
///
/// Mirrors the 28 publisher-verified USDA FoodData Central ingredients curated
/// in `apps/gastronomic-open-standard-GOS/site/src/content/ingredients/`
/// (Waves 1-3). Zero network calls, zero PHI, zero invented numbers.
const String kGosBaseBasketVersion = 'gos-base-basket-2026-12-28';

enum GosIngredientGroup { protein, legume, grain, fruit, dairy, vegetable }

class GosBasketNutritionPer100g {
  const GosBasketNutritionPer100g({
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.fiberG,
    required this.sugarG,
  });

  final double calories;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double fiberG;
  final double sugarG;
}

class GosBasketIngredient {
  const GosBasketIngredient({
    required this.gosRef,
    required this.name,
    required this.aliases,
    required this.group,
    required this.defaultPortionG,
    required this.nutritionPer100g,
    required this.fdcId,
    required this.sourceUrl,
  });

  /// Canonical GOS path relative to `site/src/content/ingredients/` without `.json`.
  final String gosRef;
  final String name;
  final List<String> aliases;
  final GosIngredientGroup group;
  final double defaultPortionG;
  final GosBasketNutritionPer100g nutritionPer100g;
  final String fdcId;
  final String sourceUrl;
}

class GosMealItemQuery {
  const GosMealItemQuery({
    required this.query,
    this.grams,
    this.servings,
  });

  final String query;
  final double? grams;
  final double? servings;
}

class GosSourceCitation {
  const GosSourceCitation({
    required this.gosRef,
    required this.fdcId,
    required this.sourceUrl,
  });

  final String gosRef;
  final String fdcId;
  final String sourceUrl;
}

class ComputedGosMeal {
  ComputedGosMeal({
    required List<MealItem> items,
    required this.nutrition,
    required this.nutritionSource,
    required this.gosDataset,
    required List<String> unmatchedQueries,
    required List<GosSourceCitation> sources,
  }) : items = List.unmodifiable(items),
       unmatchedQueries = List.unmodifiable(unmatchedQueries),
       sources = List.unmodifiable(sources);

  final List<MealItem> items;
  final Nutrition nutrition;
  final String nutritionSource;
  final String gosDataset;
  final List<String> unmatchedQueries;
  final List<GosSourceCitation> sources;
}

const List<GosBasketIngredient> kGosBaseBasket = [
  GosBasketIngredient(
    gosRef: 'proteins/huevo',
    name: 'Huevo',
    aliases: ['huevo', 'huevos', 'egg', 'huevo entero'],
    group: GosIngredientGroup.protein,
    defaultPortionG: 50,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 143,
      proteinG: 12.6,
      carbsG: 0.72,
      fatG: 9.51,
      fiberG: 0,
      sugarG: 0.37,
    ),
    fdcId: 'FDC 171287',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/171287/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'proteins/pollo',
    name: 'Pollo (Pechuga sin piel)',
    aliases: ['pollo', 'pechuga', 'pechuga de pollo', 'chicken breast'],
    group: GosIngredientGroup.protein,
    defaultPortionG: 150,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 120,
      proteinG: 22.5,
      carbsG: 0,
      fatG: 2.62,
      fiberG: 0,
      sugarG: 0,
    ),
    fdcId: 'FDC 171077',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/171077/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'proteins/pescado',
    name: 'Pescado Blanco (Bagre/Mojarra/Tilapia)',
    aliases: ['pescado', 'tilapia', 'mojarra', 'bagre', 'pescado blanco'],
    group: GosIngredientGroup.protein,
    defaultPortionG: 200,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 96,
      proteinG: 20.08,
      carbsG: 0,
      fatG: 1.7,
      fiberG: 0,
      sugarG: 0,
    ),
    fdcId: 'FDC 175176',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/175176/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'legumes/lentejas',
    name: 'Lentejas (Secas)',
    aliases: ['lenteja', 'lentejas', 'lentils'],
    group: GosIngredientGroup.legume,
    defaultPortionG: 100,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 352,
      proteinG: 24.6,
      carbsG: 63.4,
      fatG: 1.06,
      fiberG: 10.7,
      sugarG: 2.03,
    ),
    fdcId: 'FDC 172420',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/172420/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'legumes/frijol',
    name: 'Frijol Bola Roja/Cargamanto (Seco)',
    aliases: ['frijol', 'frijoles', 'fríjol', 'cargamanto', 'bola roja', 'kidney bean'],
    group: GosIngredientGroup.legume,
    defaultPortionG: 100,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 337,
      proteinG: 22.5,
      carbsG: 61.3,
      fatG: 1.06,
      fiberG: 15.2,
      sugarG: 2.1,
    ),
    fdcId: 'FDC 173744',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/173744/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'grains/avena',
    name: 'Avena',
    aliases: ['avena', 'avena en hojuelas', 'oats', 'rolled oats'],
    group: GosIngredientGroup.grain,
    defaultPortionG: 50,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 379,
      proteinG: 13.15,
      carbsG: 67.7,
      fatG: 6.52,
      fiberG: 10.1,
      sugarG: 0.99,
    ),
    fdcId: 'FDC 173904',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/173904/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'grains/arroz',
    name: 'Arroz Blanco',
    aliases: ['arroz', 'arroz blanco', 'white rice'],
    group: GosIngredientGroup.grain,
    defaultPortionG: 50,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 365,
      proteinG: 7.13,
      carbsG: 80,
      fatG: 0.66,
      fiberG: 1.3,
      sugarG: 0.12,
    ),
    fdcId: 'FDC 168877',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/168877/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'dairy/leche',
    name: 'Leche Entera',
    aliases: ['leche', 'leche entera', 'whole milk', 'milk'],
    group: GosIngredientGroup.dairy,
    defaultPortionG: 244,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 61,
      proteinG: 3.15,
      carbsG: 4.8,
      fatG: 3.25,
      fiberG: 0,
      sugarG: 5.05,
    ),
    fdcId: 'FDC 171265',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/171265/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'fruits/aguacate',
    name: 'Aguacate (Hass/Papelillo)',
    aliases: ['aguacate', 'aguacate hass', 'avocado'],
    group: GosIngredientGroup.fruit,
    defaultPortionG: 100,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 160,
      proteinG: 2,
      carbsG: 8.53,
      fatG: 14.66,
      fiberG: 6.7,
      sugarG: 0.66,
    ),
    fdcId: 'FDC 171705',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/171705/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'fruits/banano',
    name: 'Banano (Guineo)',
    aliases: ['banano', 'guineo', 'banana', 'cambur'],
    group: GosIngredientGroup.fruit,
    defaultPortionG: 118,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 89,
      proteinG: 1.09,
      carbsG: 22.84,
      fatG: 0.33,
      fiberG: 2.6,
      sugarG: 12.23,
    ),
    fdcId: 'FDC 1105314',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/1105314/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'vegetables/papa_pastusa',
    name: 'Papa Pastusa/Sabanera (Blanca)',
    aliases: ['papa', 'papa pastusa', 'papa sabanera', 'potato'],
    group: GosIngredientGroup.vegetable,
    defaultPortionG: 150,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 77,
      proteinG: 2.05,
      carbsG: 17.49,
      fatG: 0.09,
      fiberG: 2.1,
      sugarG: 0.82,
    ),
    fdcId: 'FDC 170026',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/170026/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'vegetables/tomate',
    name: 'Tomate Rojo (Maduro)',
    aliases: ['tomate', 'tomate rojo', 'tomato'],
    group: GosIngredientGroup.vegetable,
    defaultPortionG: 120,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 18,
      proteinG: 0.88,
      carbsG: 3.89,
      fatG: 0.2,
      fiberG: 1.2,
      sugarG: 2.63,
    ),
    fdcId: 'FDC 170457',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/170457/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'proteins/carne_res',
    name: 'Carne de Res (Cortes Magros)',
    aliases: ['carne de res', 'res', 'lomo de res', 'beef', 'carne magra'],
    group: GosIngredientGroup.protein,
    defaultPortionG: 150,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 142,
      proteinG: 22,
      carbsG: 0,
      fatG: 6,
      fiberG: 0,
      sugarG: 0,
    ),
    fdcId: 'FDC 173990',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/173990/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'proteins/cerdo',
    name: 'Cerdo (Lomo/Pulpa)',
    aliases: ['cerdo', 'lomo de cerdo', 'pork', 'pork tenderloin'],
    group: GosIngredientGroup.protein,
    defaultPortionG: 150,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 109,
      proteinG: 20.95,
      carbsG: 0,
      fatG: 2.17,
      fiberG: 0,
      sugarG: 0,
    ),
    fdcId: 'FDC 168249',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/168249/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'proteins/camaron',
    name: 'Camarón',
    aliases: ['camaron', 'camarón', 'camarones', 'shrimp'],
    group: GosIngredientGroup.protein,
    defaultPortionG: 100,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 85,
      proteinG: 20.1,
      carbsG: 0,
      fatG: 0.51,
      fiberG: 0,
      sugarG: 0,
    ),
    fdcId: 'FDC 175179',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/175179/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'dairy/queso',
    name: 'Queso Campesino/Cuajada/Costeño',
    aliases: ['queso', 'queso campesino', 'cuajada', 'queso fresco', 'queso costeno'],
    group: GosIngredientGroup.dairy,
    defaultPortionG: 30,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 299,
      proteinG: 18.1,
      carbsG: 3,
      fatG: 23.8,
      fiberG: 0,
      sugarG: 2.3,
    ),
    fdcId: 'FDC 172223',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/172223/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'legumes/mani',
    name: 'Maní',
    aliases: ['mani', 'maní', 'cacahuate', 'peanuts', 'peanut'],
    group: GosIngredientGroup.legume,
    defaultPortionG: 30,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 567,
      proteinG: 25.8,
      carbsG: 16.13,
      fatG: 49.24,
      fiberG: 8.5,
      sugarG: 4.72,
    ),
    fdcId: 'FDC 172430',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/172430/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'vegetables/platano_verde',
    name: 'Plátano Verde (Macho/Hartón)',
    aliases: ['platano verde', 'plátano verde', 'patacon', 'patacón', 'plantain'],
    group: GosIngredientGroup.vegetable,
    defaultPortionG: 150,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 152,
      proteinG: 1.3,
      carbsG: 36.7,
      fatG: 0.12,
      fiberG: 2.2,
      sugarG: 2.3,
    ),
    fdcId: 'FDC 168215',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/168215/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'vegetables/yuca',
    name: 'Yuca (Mandioca)',
    aliases: ['yuca', 'mandioca', 'cassava'],
    group: GosIngredientGroup.vegetable,
    defaultPortionG: 150,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 160,
      proteinG: 1.36,
      carbsG: 38.1,
      fatG: 0.28,
      fiberG: 1.8,
      sugarG: 1.7,
    ),
    fdcId: 'FDC 169985',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/169985/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'vegetables/brocoli',
    name: 'Brócoli',
    aliases: ['brocoli', 'brócoli', 'broccoli'],
    group: GosIngredientGroup.vegetable,
    defaultPortionG: 100,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 34,
      proteinG: 2.82,
      carbsG: 6.64,
      fatG: 0.37,
      fiberG: 2.6,
      sugarG: 1.7,
    ),
    fdcId: 'FDC 170379',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/170379/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'vegetables/platano_maduro',
    name: 'Plátano Maduro',
    aliases: ['platano maduro', 'plátano maduro', 'tajadas', 'maduro', 'ripe plantain'],
    group: GosIngredientGroup.fruit,
    defaultPortionG: 150,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 122,
      proteinG: 1.3,
      carbsG: 31.89,
      fatG: 0.35,
      fiberG: 1.7,
      sugarG: 17.51,
    ),
    fdcId: 'FDC 169130',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/169130/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'vegetables/zanahoria',
    name: 'Zanahoria',
    aliases: ['zanahoria', 'zanahorias', 'carrot', 'carrots'],
    group: GosIngredientGroup.vegetable,
    defaultPortionG: 61,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 41,
      proteinG: 0.93,
      carbsG: 9.58,
      fatG: 0.24,
      fiberG: 2.8,
      sugarG: 4.74,
    ),
    fdcId: 'FDC 170393',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/170393/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'vegetables/cebolla_cabezona',
    name: 'Cebolla Cabezona Blanca',
    aliases: ['cebolla', 'cebolla cabezona', 'onion', 'bulb onion'],
    group: GosIngredientGroup.vegetable,
    defaultPortionG: 100,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 40,
      proteinG: 1.1,
      carbsG: 9.34,
      fatG: 0.1,
      fiberG: 1.7,
      sugarG: 4.24,
    ),
    fdcId: 'FDC 170000',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/170000/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'vegetables/pimenton_rojo',
    name: 'Pimentón Rojo (Pimiento)',
    aliases: ['pimenton', 'pimentón', 'pimenton rojo', 'pimiento rojo', 'red bell pepper'],
    group: GosIngredientGroup.vegetable,
    defaultPortionG: 50,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 26,
      proteinG: 0.99,
      carbsG: 6.03,
      fatG: 0.3,
      fiberG: 2.1,
      sugarG: 4.2,
    ),
    fdcId: 'FDC 170108',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/170108/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'dairy/mantequilla',
    name: 'Mantequilla (Sin Sal)',
    aliases: ['mantequilla', 'mantequilla sin sal', 'butter', 'unsalted butter'],
    group: GosIngredientGroup.dairy,
    defaultPortionG: 14,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 717,
      proteinG: 0.85,
      carbsG: 0.06,
      fatG: 81.11,
      fiberG: 0,
      sugarG: 0.06,
    ),
    fdcId: 'FDC 173430',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/173430/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'fruits/limon',
    name: 'Limón (Limón Tahití/Criollo)',
    aliases: ['limon', 'limón', 'limon tahiti', 'lime', 'lemon'],
    group: GosIngredientGroup.fruit,
    defaultPortionG: 30,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 30,
      proteinG: 0.7,
      carbsG: 10.54,
      fatG: 0.2,
      fiberG: 2.8,
      sugarG: 1.69,
    ),
    fdcId: 'FDC 168155',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/168155/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'fruits/naranja',
    name: 'Naranja',
    aliases: ['naranja', 'jugo de naranja', 'zumo de naranja', 'orange', 'oranges'],
    group: GosIngredientGroup.fruit,
    defaultPortionG: 131,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 47,
      proteinG: 0.94,
      carbsG: 11.75,
      fatG: 0.12,
      fiberG: 2.4,
      sugarG: 9.35,
    ),
    fdcId: 'FDC 169097',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/169097/nutrients',
  ),
  GosBasketIngredient(
    gosRef: 'fruits/mango',
    name: 'Mango',
    aliases: ['mango', 'mangos'],
    group: GosIngredientGroup.fruit,
    defaultPortionG: 150,
    nutritionPer100g: GosBasketNutritionPer100g(
      calories: 60,
      proteinG: 0.82,
      carbsG: 14.98,
      fatG: 0.38,
      fiberG: 1.6,
      sugarG: 13.66,
    ),
    fdcId: 'FDC 169910',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/169910/nutrients',
  ),
];

String normalizeGosQuery(String text) {
  return text
      .trim()
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ü', 'u')
      .replaceAll('ñ', 'n');
}

GosBasketIngredient? findGosIngredient(String query) {
  final normalized = normalizeGosQuery(query);
  if (normalized.isEmpty) return null;

  for (final item in kGosBaseBasket) {
    if (normalizeGosQuery(item.gosRef) == normalized ||
        normalizeGosQuery('gos:ingredient:${item.gosRef}') == normalized ||
        normalizeGosQuery(item.name) == normalized ||
        item.aliases.any((alias) => normalizeGosQuery(alias) == normalized)) {
      return item;
    }
  }

  for (final item in kGosBaseBasket) {
    if (normalizeGosQuery(item.name).contains(normalized) ||
        item.aliases.any((alias) => normalizeGosQuery(alias).contains(normalized))) {
      return item;
    }
  }

  return null;
}

double _round1(double value) => (value * 10).round() / 10;

ComputedGosMeal computeMealFromGosBasket(List<GosMealItemQuery> entries) {
  final items = <MealItem>[];
  final unmatchedQueries = <String>[];
  final sources = <GosSourceCitation>[];
  final seenRefs = <String>{};

  double calories = 0;
  double proteinG = 0;
  double carbsG = 0;
  double fatG = 0;
  double fiberG = 0;
  double sugarG = 0;

  for (final entry in entries) {
    final ingredient = findGosIngredient(entry.query);
    if (ingredient == null) {
      unmatchedQueries.add(entry.query);
      continue;
    }

    final grams = (entry.grams != null && entry.grams! > 0)
        ? entry.grams!
        : (entry.servings != null && entry.servings! > 0)
            ? entry.servings! * ingredient.defaultPortionG
            : ingredient.defaultPortionG;

    final factor = grams / 100.0;
    calories += ingredient.nutritionPer100g.calories * factor;
    proteinG += ingredient.nutritionPer100g.proteinG * factor;
    carbsG += ingredient.nutritionPer100g.carbsG * factor;
    fatG += ingredient.nutritionPer100g.fatG * factor;
    fiberG += ingredient.nutritionPer100g.fiberG * factor;
    sugarG += ingredient.nutritionPer100g.sugarG * factor;

    items.add(
      MealItem(
        ref: 'gos:ingredient:${ingredient.gosRef}',
        grams: grams.round(),
        servings: entry.servings,
      ),
    );

    if (seenRefs.add(ingredient.gosRef)) {
      sources.add(
        GosSourceCitation(
          gosRef: ingredient.gosRef,
          fdcId: ingredient.fdcId,
          sourceUrl: ingredient.sourceUrl,
        ),
      );
    }
  }

  return ComputedGosMeal(
    items: items,
    nutrition: Nutrition(
      calories: calories.round(),
      proteinG: _round1(proteinG),
      fatG: _round1(fatG),
      carbsG: _round1(carbsG),
      fiberG: _round1(fiberG),
      sugarG: _round1(sugarG),
      micros: const {},
    ),
    nutritionSource: 'computed',
    gosDataset: kGosBaseBasketVersion,
    unmatchedQueries: unmatchedQueries,
    sources: sources,
  );
}
