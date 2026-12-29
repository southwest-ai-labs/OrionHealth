import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:health_contract/health_contract.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/agent_brief_builder.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/gos_base_basket.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/nutrition_energy_engine.dart';

/// Fase 6 — OrionHealth Flutter UI for Local-First Meal Logging (GOS 28 USDA FDC),
/// Deterministic L0 Energy/Protein Balance (`nutrition_energy_engine.dart`),
/// and ADR-ORION-002 Anti-Nocebo Agent Brief (`agent_brief_builder.dart`).
///
/// Zero network calls, zero PHI leakage, zero Isar codegen dependencies.
class NutritionAgentScreen extends StatefulWidget {
  const NutritionAgentScreen({
    super.key,
    required this.date,
    required this.profile,
    this.initialMeals = const [],
    this.initialMealNotes = const [],
    this.initialWorkouts = const [],
    this.allergens = const [],
    this.conditions = const [],
    this.onMealLogged,
    this.onExportDietaryProfile,
  });

  final String date;
  final MetabolicProfile profile;
  final List<MealLog> initialMeals;
  final List<String> initialMealNotes;
  final List<WorkoutSession> initialWorkouts;
  final List<String> allergens;
  final List<ClinicalConditionInput> conditions;
  final ValueChanged<MealLog>? onMealLogged;
  final ValueChanged<ZeroPhiDietaryContext>? onExportDietaryProfile;

  @override
  State<NutritionAgentScreen> createState() => _NutritionAgentScreenState();
}

class _NutritionAgentScreenState extends State<NutritionAgentScreen> {
  late List<MealLog> _meals;
  late List<String> _mealNotes;
  String _selectedMealType = 'breakfast';
  String _selectedGosRef = kGosBaseBasket.first.gosRef;
  final TextEditingController _gramsController = TextEditingController(
    text: '${kGosBaseBasket.first.defaultPortionG.round()}',
  );
  final List<GosMealItemQuery> _draftItems = [];

  @override
  void initState() {
    super.initState();
    _meals = List<MealLog>.from(widget.initialMeals);
    _mealNotes = List<String>.from(widget.initialMealNotes);
  }

  @override
  void dispose() {
    _gramsController.dispose();
    super.dispose();
  }

  GosBasketIngredient get _selectedIngredient => kGosBaseBasket.firstWhere(
    (item) => item.gosRef == _selectedGosRef,
    orElse: () => kGosBaseBasket.first,
  );

  void _onIngredientChanged(String? gosRef) {
    if (gosRef == null) return;
    final found = kGosBaseBasket.firstWhere(
      (item) => item.gosRef == gosRef,
      orElse: () => kGosBaseBasket.first,
    );
    setState(() {
      _selectedGosRef = found.gosRef;
      _gramsController.text = '${found.defaultPortionG.round()}';
    });
  }

  void _addDraftItem() {
    final parsedGrams = double.tryParse(_gramsController.text.trim());
    final grams = (parsedGrams != null && parsedGrams > 0)
        ? parsedGrams
        : _selectedIngredient.defaultPortionG;

    setState(() {
      _draftItems.add(GosMealItemQuery(query: _selectedGosRef, grams: grams));
    });
  }

  void _saveDraftMeal() {
    final queries = _draftItems.isNotEmpty
        ? List<GosMealItemQuery>.from(_draftItems)
        : [
            GosMealItemQuery(
              query: _selectedGosRef,
              grams:
                  double.tryParse(_gramsController.text.trim()) ??
                  _selectedIngredient.defaultPortionG,
            ),
          ];

    final computed = computeMealFromGosBasket(queries);
    if (computed.items.isEmpty) return;

    final meal = MealLog(
      consumedAt: '${widget.date}T12:00:00Z',
      mealType: _selectedMealType,
      items: computed.items,
      nutrition: computed.nutrition,
      nutritionSource: computed.nutritionSource,
      origin: const MealOrigin(app: 'orionhealth'),
    );

    setState(() {
      _meals.add(meal);
      _draftItems.clear();
    });

    widget.onMealLogged?.call(meal);
  }

  Color _severityColor(BuildContext context, BriefCardSeverity severity) {
    final scheme = Theme.of(context).colorScheme;
    switch (severity) {
      case BriefCardSeverity.redFlag:
        return scheme.errorContainer;
      case BriefCardSeverity.clinicalCaution:
        return scheme.tertiaryContainer;
      case BriefCardSeverity.warning:
        return scheme.secondaryContainer;
      case BriefCardSeverity.info:
        return scheme.surfaceContainerHighest;
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = evaluateDailyNutritionEnergy(
      DailyNutritionEnergyInput(
        date: widget.date,
        profile: widget.profile,
        meals: _meals,
        mealNotes: _mealNotes,
        workouts: widget.initialWorkouts,
        allergens: widget.allergens,
        conditions: widget.conditions,
      ),
    );
    final brief = buildDailyAgentBrief(report);
    final draftPreview = _draftItems.isNotEmpty
        ? computeMealFromGosBasket(_draftItems)
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nutrición y Agente Local (L0)'),
        actions: [
          IconButton(
            key: const Key('export_zero_phi_profile_btn'),
            tooltip: 'Exportar perfil dietario (cero PHI)',
            icon: const Icon(Icons.ios_share),
            onPressed: () {
              widget.onExportDietaryProfile?.call(brief.zeroPhiDietaryContext);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Perfil cero PHI listo: ${jsonEncode(brief.zeroPhiDietaryContext.toJson())}',
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildQuickLogCard(context, draftPreview),
          const SizedBox(height: 16),
          ...brief.cards.map(
            (card) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                color: _severityColor(context, card.severity),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      ...card.bullets.map(
                        (bullet) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text('• $bullet'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (brief.doctorQuestions.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Preguntas para consulta médica',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    ...brief.doctorQuestions.map(
                      (q) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('• $q'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQuickLogCard(
    BuildContext context,
    ComputedGosMeal? draftPreview,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Registro rápido GOS (${kGosBaseBasket.length} básicos USDA FDC)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: const Key('meal_type_dropdown'),
                    initialValue: _selectedMealType,
                    decoration: const InputDecoration(
                      labelText: 'Comida',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'breakfast',
                        child: Text('Desayuno'),
                      ),
                      DropdownMenuItem(value: 'lunch', child: Text('Almuerzo')),
                      DropdownMenuItem(value: 'dinner', child: Text('Cena')),
                      DropdownMenuItem(value: 'snack', child: Text('Snack')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedMealType = v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 110,
                  child: TextField(
                    key: const Key('grams_input'),
                    controller: _gramsController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Gramos',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const Key('gos_ingredient_dropdown'),
              initialValue: _selectedGosRef,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Ingrediente GOS',
                border: OutlineInputBorder(),
              ),
              items: kGosBaseBasket
                  .map(
                    (item) => DropdownMenuItem<String>(
                      value: item.gosRef,
                      child: Text(
                        '${item.name} (${item.nutritionPer100g.proteinG}g prot/100g)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: _onIngredientChanged,
            ),
            if (draftPreview != null) ...[
              const SizedBox(height: 10),
              Text(
                'Borrador (${draftPreview.items.length} ítems): '
                '${draftPreview.nutrition.calories} kcal · '
                '${draftPreview.nutrition.proteinG} g prot · '
                '${draftPreview.nutrition.carbsG} g carbs · '
                '${draftPreview.nutrition.fatG} g grasa',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton.icon(
                  key: const Key('add_gos_item_btn'),
                  onPressed: _addDraftItem,
                  icon: const Icon(Icons.add),
                  label: const Text('Agregar ítem'),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  key: const Key('save_gos_meal_btn'),
                  onPressed: _saveDraftMeal,
                  icon: const Icon(Icons.check),
                  label: const Text('Guardar comida'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
