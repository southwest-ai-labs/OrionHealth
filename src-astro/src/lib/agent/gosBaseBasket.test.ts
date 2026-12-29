import { describe, expect, it } from 'vitest';
import {
  GOS_BASE_BASKET,
  GOS_BASE_BASKET_VERSION,
  computeMealFromGosBasket,
  findGosIngredient,
} from './gosBaseBasket';

describe('gosBaseBasket', () => {
  it('contains 28 publisher-verified USDA FDC ingredients with valid URLs', () => {
    expect(GOS_BASE_BASKET).toHaveLength(28);
    for (const item of GOS_BASE_BASKET) {
      expect(item.fdcId).toMatch(/^FDC \d+$/);
      expect(item.sourceUrl).toMatch(/^https:\/\/fdc\.nal\.usda\.gov\/food-details\/\d+\/nutrients$/);
      expect(item.nutritionPer100g.calories).toBeGreaterThan(0);
    }
  });

  it('finds ingredients by canonical gosRef, name, and Spanish/English aliases (accent-insensitive)', () => {
    expect(findGosIngredient('proteins/huevo')?.fdcId).toBe('FDC 171287');
    expect(findGosIngredient('huevos')?.gosRef).toBe('proteins/huevo');
    expect(findGosIngredient('pechuga de pollo')?.gosRef).toBe('proteins/pollo');
    expect(findGosIngredient('fríjol')?.gosRef).toBe('legumes/frijol');
    expect(findGosIngredient('frijol')?.gosRef).toBe('legumes/frijol');
    expect(findGosIngredient('avena en hojuelas')?.gosRef).toBe('grains/avena');
    expect(findGosIngredient('carne de res')?.fdcId).toBe('FDC 173990');
    expect(findGosIngredient('maní')?.fdcId).toBe('FDC 172430');
    expect(findGosIngredient('plátano verde')?.fdcId).toBe('FDC 168215');
    expect(findGosIngredient('brócoli')?.fdcId).toBe('FDC 170379');
    expect(findGosIngredient('plátano maduro')?.fdcId).toBe('FDC 169130');
    expect(findGosIngredient('naranja')?.fdcId).toBe('FDC 169097');
    expect(findGosIngredient('mango')?.fdcId).toBe('FDC 169910');
    expect(findGosIngredient('inexistente')).toBeUndefined();
  });

  it('computes high-protein breakfast macros accurately from servings and grams', () => {
    // 3 huevos (150g) + 50g avena + 244g leche entera (1 vaso)
    const meal = computeMealFromGosBasket([
      { query: 'huevos', servings: 3 }, // 3 * 50g = 150g -> 18.9g prot, 214.5 kcal
      { query: 'avena', grams: 50 }, // 50g -> 6.575g prot, 189.5 kcal
      { query: 'leche entera' }, // default 244g -> 7.686g prot, 148.84 kcal
    ]);

    expect(meal.unmatchedQueries).toEqual([]);
    expect(meal.items).toHaveLength(3);
    expect(meal.items[0]?.ref).toBe('gos:ingredient:proteins/huevo');
    expect(meal.nutritionSource).toBe('computed');
    expect(meal.gosDataset).toBe(GOS_BASE_BASKET_VERSION);
    expect(meal.nutrition.protein_g).toBeCloseTo(33.2, 1);
    expect(meal.nutrition.calories).toBe(553);
    expect(meal.sources).toHaveLength(3);
  });

  it('reports unmatched items without dropping valid items', () => {
    const meal = computeMealFromGosBasket([
      { query: 'pechuga', grams: 150 },
      { query: 'arepa_casera_no_curada', grams: 80 },
    ]);

    expect(meal.items).toHaveLength(1);
    expect(meal.nutrition.protein_g).toBeCloseTo(33.8, 1);
    expect(meal.unmatchedQueries).toEqual(['arepa_casera_no_curada']);
  });

  it('computes Wave 2 Colombian lunch macros accurately', () => {
    const meal = computeMealFromGosBasket([
      { query: 'carne de res', grams: 150 },
      { query: 'platano verde', grams: 150 },
      { query: 'brocoli', grams: 100 },
    ]);

    expect(meal.unmatchedQueries).toEqual([]);
    expect(meal.items).toHaveLength(3);
    expect(meal.nutrition.calories).toBe(475);
    expect(meal.nutrition.protein_g).toBeCloseTo(37.8, 1);
    expect(meal.nutrition.carbs_g).toBeCloseTo(61.7, 1);
    expect(meal.nutrition.fat_g).toBeCloseTo(9.5, 1);
  });
});
