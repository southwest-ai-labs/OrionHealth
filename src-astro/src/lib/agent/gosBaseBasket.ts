/**
 * GOS Curated Base Basket (Offline Local Index for OrionHealth Web)
 *
 * Mirrors the 28 publisher-verified USDA FoodData Central ingredients curated
 * in `apps/gastronomic-open-standard-GOS/site/src/content/ingredients/`.
 *
 * Zero network calls, zero PHI, zero invented numbers: every entry carries its
 * exact `gosRef`, `fdcId`, and `sourceUrl`.
 */

import type { MealItem, MealNutrition } from '../contracts/types';

export interface GosBasketNutritionPer100g {
  readonly calories: number;
  readonly protein_g: number;
  readonly carbs_g: number;
  readonly fat_g: number;
  readonly fiber_g: number;
  readonly sugar_g: number;
}

export interface GosBasketIngredient {
  /** Canonical GOS path relative to site/src/content/ingredients/ without .json */
  readonly gosRef: string;
  readonly name: string;
  readonly aliases: readonly string[];
  readonly group: 'Protein' | 'Legume' | 'Grain' | 'Fruit' | 'Dairy' | 'Vegetable';
  readonly defaultPortionG: number;
  readonly nutritionPer100g: GosBasketNutritionPer100g;
  readonly fdcId: string;
  readonly sourceUrl: string;
}

export const GOS_BASE_BASKET_VERSION = 'gos-base-basket-2026-12-28';

export const GOS_BASE_BASKET: readonly GosBasketIngredient[] = [
  {
    gosRef: 'proteins/huevo',
    name: 'Huevo',
    aliases: ['huevo', 'huevos', 'egg', 'huevo entero'],
    group: 'Protein',
    defaultPortionG: 50,
    nutritionPer100g: {
      calories: 143,
      protein_g: 12.6,
      carbs_g: 0.72,
      fat_g: 9.51,
      fiber_g: 0,
      sugar_g: 0.37,
    },
    fdcId: 'FDC 171287',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/171287/nutrients',
  },
  {
    gosRef: 'proteins/pollo',
    name: 'Pollo (Pechuga sin piel)',
    aliases: ['pollo', 'pechuga', 'pechuga de pollo', 'chicken breast'],
    group: 'Protein',
    defaultPortionG: 150,
    nutritionPer100g: {
      calories: 120,
      protein_g: 22.5,
      carbs_g: 0,
      fat_g: 2.62,
      fiber_g: 0,
      sugar_g: 0,
    },
    fdcId: 'FDC 171077',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/171077/nutrients',
  },
  {
    gosRef: 'proteins/pescado',
    name: 'Pescado Blanco (Bagre/Mojarra/Tilapia)',
    aliases: ['pescado', 'tilapia', 'mojarra', 'bagre', 'pescado blanco'],
    group: 'Protein',
    defaultPortionG: 200,
    nutritionPer100g: {
      calories: 96,
      protein_g: 20.08,
      carbs_g: 0,
      fat_g: 1.7,
      fiber_g: 0,
      sugar_g: 0,
    },
    fdcId: 'FDC 175176',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/175176/nutrients',
  },
  {
    gosRef: 'legumes/lentejas',
    name: 'Lentejas (Secas)',
    aliases: ['lenteja', 'lentejas', 'lentils'],
    group: 'Legume',
    defaultPortionG: 100,
    nutritionPer100g: {
      calories: 352,
      protein_g: 24.6,
      carbs_g: 63.4,
      fat_g: 1.06,
      fiber_g: 10.7,
      sugar_g: 2.03,
    },
    fdcId: 'FDC 172420',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/172420/nutrients',
  },
  {
    gosRef: 'legumes/frijol',
    name: 'Frijol Bola Roja/Cargamanto (Seco)',
    aliases: ['frijol', 'frijoles', 'fríjol', 'cargamanto', 'bola roja', 'kidney bean'],
    group: 'Legume',
    defaultPortionG: 100,
    nutritionPer100g: {
      calories: 337,
      protein_g: 22.5,
      carbs_g: 61.3,
      fat_g: 1.06,
      fiber_g: 15.2,
      sugar_g: 2.1,
    },
    fdcId: 'FDC 173744',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/173744/nutrients',
  },
  {
    gosRef: 'grains/avena',
    name: 'Avena',
    aliases: ['avena', 'avena en hojuelas', 'oats', 'rolled oats'],
    group: 'Grain',
    defaultPortionG: 50,
    nutritionPer100g: {
      calories: 379,
      protein_g: 13.15,
      carbs_g: 67.7,
      fat_g: 6.52,
      fiber_g: 10.1,
      sugar_g: 0.99,
    },
    fdcId: 'FDC 173904',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/173904/nutrients',
  },
  {
    gosRef: 'grains/arroz',
    name: 'Arroz Blanco',
    aliases: ['arroz', 'arroz blanco', 'white rice'],
    group: 'Grain',
    defaultPortionG: 50,
    nutritionPer100g: {
      calories: 365,
      protein_g: 7.13,
      carbs_g: 80,
      fat_g: 0.66,
      fiber_g: 1.3,
      sugar_g: 0.12,
    },
    fdcId: 'FDC 168877',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/168877/nutrients',
  },
  {
    gosRef: 'dairy/leche',
    name: 'Leche Entera',
    aliases: ['leche', 'leche entera', 'whole milk', 'milk'],
    group: 'Dairy',
    defaultPortionG: 244,
    nutritionPer100g: {
      calories: 61,
      protein_g: 3.15,
      carbs_g: 4.8,
      fat_g: 3.25,
      fiber_g: 0,
      sugar_g: 5.05,
    },
    fdcId: 'FDC 171265',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/171265/nutrients',
  },
  {
    gosRef: 'fruits/aguacate',
    name: 'Aguacate (Hass/Papelillo)',
    aliases: ['aguacate', 'aguacate hass', 'avocado'],
    group: 'Fruit',
    defaultPortionG: 100,
    nutritionPer100g: {
      calories: 160,
      protein_g: 2,
      carbs_g: 8.53,
      fat_g: 14.66,
      fiber_g: 6.7,
      sugar_g: 0.66,
    },
    fdcId: 'FDC 171705',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/171705/nutrients',
  },
  {
    gosRef: 'fruits/banano',
    name: 'Banano (Guineo)',
    aliases: ['banano', 'guineo', 'banana', 'cambur'],
    group: 'Fruit',
    defaultPortionG: 118,
    nutritionPer100g: {
      calories: 89,
      protein_g: 1.09,
      carbs_g: 22.84,
      fat_g: 0.33,
      fiber_g: 2.6,
      sugar_g: 12.23,
    },
    fdcId: 'FDC 1105314',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/1105314/nutrients',
  },
  {
    gosRef: 'vegetables/papa_pastusa',
    name: 'Papa Pastusa/Sabanera (Blanca)',
    aliases: ['papa', 'papa pastusa', 'papa sabanera', 'potato'],
    group: 'Vegetable',
    defaultPortionG: 150,
    nutritionPer100g: {
      calories: 77,
      protein_g: 2.05,
      carbs_g: 17.49,
      fat_g: 0.09,
      fiber_g: 2.1,
      sugar_g: 0.82,
    },
    fdcId: 'FDC 170026',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/170026/nutrients',
  },
  {
    gosRef: 'vegetables/tomate',
    name: 'Tomate Rojo (Maduro)',
    aliases: ['tomate', 'tomate rojo', 'tomato'],
    group: 'Vegetable',
    defaultPortionG: 120,
    nutritionPer100g: {
      calories: 18,
      protein_g: 0.88,
      carbs_g: 3.89,
      fat_g: 0.2,
      fiber_g: 1.2,
      sugar_g: 2.63,
    },
    fdcId: 'FDC 170457',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/170457/nutrients',
  },
  {
    gosRef: 'proteins/carne_res',
    name: 'Carne de Res (Cortes Magros)',
    aliases: ['carne de res', 'res', 'lomo de res', 'beef', 'carne magra'],
    group: 'Protein',
    defaultPortionG: 150,
    nutritionPer100g: {
      calories: 142,
      protein_g: 22,
      carbs_g: 0,
      fat_g: 6,
      fiber_g: 0,
      sugar_g: 0,
    },
    fdcId: 'FDC 173990',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/173990/nutrients',
  },
  {
    gosRef: 'proteins/cerdo',
    name: 'Cerdo (Lomo/Pulpa)',
    aliases: ['cerdo', 'lomo de cerdo', 'pork', 'pork tenderloin'],
    group: 'Protein',
    defaultPortionG: 150,
    nutritionPer100g: {
      calories: 109,
      protein_g: 20.95,
      carbs_g: 0,
      fat_g: 2.17,
      fiber_g: 0,
      sugar_g: 0,
    },
    fdcId: 'FDC 168249',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/168249/nutrients',
  },
  {
    gosRef: 'proteins/camaron',
    name: 'Camarón',
    aliases: ['camaron', 'camarón', 'camarones', 'shrimp'],
    group: 'Protein',
    defaultPortionG: 100,
    nutritionPer100g: {
      calories: 85,
      protein_g: 20.1,
      carbs_g: 0,
      fat_g: 0.51,
      fiber_g: 0,
      sugar_g: 0,
    },
    fdcId: 'FDC 175179',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/175179/nutrients',
  },
  {
    gosRef: 'dairy/queso',
    name: 'Queso Campesino/Cuajada/Costeño',
    aliases: ['queso', 'queso campesino', 'cuajada', 'queso fresco', 'queso costeno'],
    group: 'Dairy',
    defaultPortionG: 30,
    nutritionPer100g: {
      calories: 299,
      protein_g: 18.1,
      carbs_g: 3,
      fat_g: 23.8,
      fiber_g: 0,
      sugar_g: 2.3,
    },
    fdcId: 'FDC 172223',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/172223/nutrients',
  },
  {
    gosRef: 'legumes/mani',
    name: 'Maní',
    aliases: ['mani', 'maní', 'cacahuate', 'peanuts', 'peanut'],
    group: 'Legume',
    defaultPortionG: 30,
    nutritionPer100g: {
      calories: 567,
      protein_g: 25.8,
      carbs_g: 16.13,
      fat_g: 49.24,
      fiber_g: 8.5,
      sugar_g: 4.72,
    },
    fdcId: 'FDC 172430',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/172430/nutrients',
  },
  {
    gosRef: 'vegetables/platano_verde',
    name: 'Plátano Verde (Macho/Hartón)',
    aliases: ['platano verde', 'plátano verde', 'patacon', 'patacón', 'plantain'],
    group: 'Vegetable',
    defaultPortionG: 150,
    nutritionPer100g: {
      calories: 152,
      protein_g: 1.3,
      carbs_g: 36.7,
      fat_g: 0.12,
      fiber_g: 2.2,
      sugar_g: 2.3,
    },
    fdcId: 'FDC 168215',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/168215/nutrients',
  },
  {
    gosRef: 'vegetables/yuca',
    name: 'Yuca (Mandioca)',
    aliases: ['yuca', 'mandioca', 'cassava'],
    group: 'Vegetable',
    defaultPortionG: 150,
    nutritionPer100g: {
      calories: 160,
      protein_g: 1.36,
      carbs_g: 38.1,
      fat_g: 0.28,
      fiber_g: 1.8,
      sugar_g: 1.7,
    },
    fdcId: 'FDC 169985',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/169985/nutrients',
  },
  {
    gosRef: 'vegetables/brocoli',
    name: 'Brócoli',
    aliases: ['brocoli', 'brócoli', 'broccoli'],
    group: 'Vegetable',
    defaultPortionG: 100,
    nutritionPer100g: {
      calories: 34,
      protein_g: 2.82,
      carbs_g: 6.64,
      fat_g: 0.37,
      fiber_g: 2.6,
      sugar_g: 1.7,
    },
    fdcId: 'FDC 170379',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/170379/nutrients',
  },
  {
    gosRef: 'vegetables/platano_maduro',
    name: 'Plátano Maduro',
    aliases: ['platano maduro', 'plátano maduro', 'tajadas', 'maduro', 'ripe plantain'],
    group: 'Fruit',
    defaultPortionG: 150,
    nutritionPer100g: {
      calories: 122,
      protein_g: 1.3,
      carbs_g: 31.89,
      fat_g: 0.35,
      fiber_g: 1.7,
      sugar_g: 17.51,
    },
    fdcId: 'FDC 169130',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/169130/nutrients',
  },
  {
    gosRef: 'vegetables/zanahoria',
    name: 'Zanahoria',
    aliases: ['zanahoria', 'zanahorias', 'carrot', 'carrots'],
    group: 'Vegetable',
    defaultPortionG: 61,
    nutritionPer100g: {
      calories: 41,
      protein_g: 0.93,
      carbs_g: 9.58,
      fat_g: 0.24,
      fiber_g: 2.8,
      sugar_g: 4.74,
    },
    fdcId: 'FDC 170393',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/170393/nutrients',
  },
  {
    gosRef: 'vegetables/cebolla_cabezona',
    name: 'Cebolla Cabezona Blanca',
    aliases: ['cebolla', 'cebolla cabezona', 'onion', 'bulb onion'],
    group: 'Vegetable',
    defaultPortionG: 100,
    nutritionPer100g: {
      calories: 40,
      protein_g: 1.1,
      carbs_g: 9.34,
      fat_g: 0.1,
      fiber_g: 1.7,
      sugar_g: 4.24,
    },
    fdcId: 'FDC 170000',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/170000/nutrients',
  },
  {
    gosRef: 'vegetables/pimenton_rojo',
    name: 'Pimentón Rojo (Pimiento)',
    aliases: ['pimenton', 'pimentón', 'pimenton rojo', 'pimiento rojo', 'red bell pepper'],
    group: 'Vegetable',
    defaultPortionG: 50,
    nutritionPer100g: {
      calories: 26,
      protein_g: 0.99,
      carbs_g: 6.03,
      fat_g: 0.3,
      fiber_g: 2.1,
      sugar_g: 4.2,
    },
    fdcId: 'FDC 170108',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/170108/nutrients',
  },
  {
    gosRef: 'dairy/mantequilla',
    name: 'Mantequilla (Sin Sal)',
    aliases: ['mantequilla', 'mantequilla sin sal', 'butter', 'unsalted butter'],
    group: 'Dairy',
    defaultPortionG: 14,
    nutritionPer100g: {
      calories: 717,
      protein_g: 0.85,
      carbs_g: 0.06,
      fat_g: 81.11,
      fiber_g: 0,
      sugar_g: 0.06,
    },
    fdcId: 'FDC 173430',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/173430/nutrients',
  },
  {
    gosRef: 'fruits/limon',
    name: 'Limón (Limón Tahití/Criollo)',
    aliases: ['limon', 'limón', 'limon tahiti', 'lime', 'lemon'],
    group: 'Fruit',
    defaultPortionG: 30,
    nutritionPer100g: {
      calories: 30,
      protein_g: 0.7,
      carbs_g: 10.54,
      fat_g: 0.2,
      fiber_g: 2.8,
      sugar_g: 1.69,
    },
    fdcId: 'FDC 168155',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/168155/nutrients',
  },
  {
    gosRef: 'fruits/naranja',
    name: 'Naranja',
    aliases: ['naranja', 'jugo de naranja', 'zumo de naranja', 'orange', 'oranges'],
    group: 'Fruit',
    defaultPortionG: 131,
    nutritionPer100g: {
      calories: 47,
      protein_g: 0.94,
      carbs_g: 11.75,
      fat_g: 0.12,
      fiber_g: 2.4,
      sugar_g: 9.35,
    },
    fdcId: 'FDC 169097',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/169097/nutrients',
  },
  {
    gosRef: 'fruits/mango',
    name: 'Mango',
    aliases: ['mango', 'mangos'],
    group: 'Fruit',
    defaultPortionG: 150,
    nutritionPer100g: {
      calories: 60,
      protein_g: 0.82,
      carbs_g: 14.98,
      fat_g: 0.38,
      fiber_g: 1.6,
      sugar_g: 13.66,
    },
    fdcId: 'FDC 169910',
    sourceUrl: 'https://fdc.nal.usda.gov/food-details/169910/nutrients',
  },
];

function normalizeQuery(text: string): string {
  return text
    .trim()
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '');
}

/**
 * Look up a curated GOS base-basket ingredient by canonical `gosRef`, name, or alias.
 */
export function findGosIngredient(query: string): GosBasketIngredient | undefined {
  const norm = normalizeQuery(query);
  if (!norm) return undefined;

  return GOS_BASE_BASKET.find((item) => {
    if (normalizeQuery(item.gosRef) === norm) return true;
    if (normalizeQuery(item.name) === norm) return true;
    return item.aliases.some((alias) => normalizeQuery(alias) === norm);
  });
}

export interface MealPortionInput {
  /** GOS ref, ingredient name, or alias (e.g. 'proteins/huevo', 'huevos', 'avena') */
  query: string;
  /** Weight in grams; defaults to the ingredient's `defaultPortionG` if omitted */
  grams?: number;
  /** Number of servings (multiplies `grams` or `defaultPortionG`); defaults to 1 */
  servings?: number;
}

export interface ComputedMealNutrition {
  items: MealItem[];
  nutrition: MealNutrition;
  nutritionSource: 'computed';
  gosDataset: string;
  unmatchedQueries: string[];
  sources: Array<{ gosRef: string; fdcId: string; sourceUrl: string }>;
}

function round1(value: number): number {
  return Math.round(value * 10) / 10;
}

/**
 * Compute offline MealLog items and total macros from the curated GOS base basket.
 */
export function computeMealFromGosBasket(inputs: readonly MealPortionInput[]): ComputedMealNutrition {
  const items: MealItem[] = [];
  const unmatchedQueries: string[] = [];
  const sources: Array<{ gosRef: string; fdcId: string; sourceUrl: string }> = [];

  let calories = 0;
  let proteinG = 0;
  let carbsG = 0;
  let fatG = 0;
  let fiberG = 0;
  let sugarG = 0;

  for (const input of inputs) {
    const matched = findGosIngredient(input.query);
    if (!matched) {
      unmatchedQueries.push(input.query);
      continue;
    }

    const servings = typeof input.servings === 'number' && input.servings > 0 ? input.servings : 1;
    const baseGrams = typeof input.grams === 'number' && input.grams > 0 ? input.grams : matched.defaultPortionG;
    const totalGrams = baseGrams * servings;
    const factor = totalGrams / 100;

    calories += matched.nutritionPer100g.calories * factor;
    proteinG += matched.nutritionPer100g.protein_g * factor;
    carbsG += matched.nutritionPer100g.carbs_g * factor;
    fatG += matched.nutritionPer100g.fat_g * factor;
    fiberG += matched.nutritionPer100g.fiber_g * factor;
    sugarG += matched.nutritionPer100g.sugar_g * factor;

    items.push({
      ref: `gos:ingredient:${matched.gosRef}`,
      grams: round1(totalGrams),
      servings,
    });

    if (!sources.some((s) => s.gosRef === matched.gosRef)) {
      sources.push({
        gosRef: matched.gosRef,
        fdcId: matched.fdcId,
        sourceUrl: matched.sourceUrl,
      });
    }
  }

  return {
    items,
    nutrition: {
      calories: Math.round(calories),
      protein_g: round1(proteinG),
      fat_g: round1(fatG),
      carbs_g: round1(carbsG),
      fiber_g: round1(fiberG),
      sugar_g: round1(sugarG),
      micros: {},
    },
    nutritionSource: 'computed',
    gosDataset: GOS_BASE_BASKET_VERSION,
    unmatchedQueries,
    sources,
  };
}
