<script lang="ts">
  import { onDestroy, onMount } from 'svelte';
  import { getServices } from '../../../lib/contracts/services';
  import type {
    Allergy,
    Condition,
    MealLog,
    MealType,
    Medication,
    VitalReading,
    WorkoutRecord,
  } from '../../../lib/contracts/types';
  import {
    GOS_BASE_BASKET,
    computeMealFromGosBasket,
    type MealPortionInput,
  } from '../../../lib/agent/gosBaseBasket';
  import {
    evaluateDailyNutritionEnergy,
    type MetabolicProfile,
  } from '../../../lib/agent/nutritionEnergyEngine';
  import { buildDailyAgentBrief } from '../../../lib/agent/agentBriefBuilder';
  import {
    exportDietaryProfileFile,
    generateUlid,
    importSwalHealthFile,
  } from '../../../lib/app/real/ecosystemExchange';

  const services = getServices();
  const owner = services.vault.memberId();

  let meals = $state<MealLog[]>([]);
  let workouts = $state<WorkoutRecord[]>([]);
  let vitals = $state<VitalReading[]>([]);
  let conditions = $state<Condition[]>([]);
  let allergies = $state<Allergy[]>([]);
  let medications = $state<Medication[]>([]);

  let showForm = $state(false);
  let mealType = $state<MealType>('breakfast');
  let description = $state('');
  let selectedRef = $state<string>(GOS_BASE_BASKET[0]?.gosRef ?? 'proteins/huevo');
  let portionGrams = $state<number>(GOS_BASE_BASKET[0]?.defaultPortionG ?? 50);
  let draftIngredients = $state<Array<{ gosRef: string; name: string; grams: number }>>([]);
  let exchangeStatus = $state<string>('');
  let lastSubject = $state<string | null>(null);
  let lastExportedJson = $state<string>('');

  // Baseline adult profile; uses latest logged weight vital automatically when present.
  const defaultProfile: MetabolicProfile = {
    heightCm: 172,
    ageYears: 32,
    sex: 'male',
    activityLevel: 'light',
  };

  function todayIsoLocal(): string {
    const now = new Date();
    const y = now.getFullYear();
    const m = String(now.getMonth() + 1).padStart(2, '0');
    const d = String(now.getDate()).padStart(2, '0');
    return `${y}-${m}-${d}`;
  }

  let computedPreview = $derived.by(() => {
    const inputs: MealPortionInput[] = draftIngredients.map((item) => ({
      query: item.gosRef,
      grams: item.grams,
    }));
    return computeMealFromGosBasket(inputs);
  });

  let dailyBrief = $derived.by(() => {
    const report = evaluateDailyNutritionEnergy({
      date: todayIsoLocal(),
      timezoneOffsetMinutes: -new Date().getTimezoneOffset(),
      profile: defaultProfile,
      meals,
      workouts,
      vitals,
      conditions,
      allergies,
      medications,
    });
    return buildDailyAgentBrief(report);
  });

  let sortedMeals = $derived.by(() => [...meals].sort((a, b) => b.at - a.at));

  async function load() {
    if (!owner) return;
    const [m, w, v, c, a, med] = await Promise.all([
      services.records.list('meal', owner),
      services.records.list('workout', owner),
      services.records.list('vital', owner),
      services.records.list('condition', owner),
      services.records.list('allergy', owner),
      services.records.list('medication', owner),
    ]);
    meals = m;
    workouts = w;
    vitals = v;
    conditions = c;
    allergies = a;
    medications = med;
  }

  let unsub: (() => void) | undefined;
  onMount(() => {
    load();
    unsub = services.records.onChange(() => {
      load();
    });
  });

  onDestroy(() => {
    if (unsub) unsub();
  });

  function handleSelectChange(ref: string) {
    selectedRef = ref;
    const found = GOS_BASE_BASKET.find((item) => item.gosRef === ref);
    if (found) {
      portionGrams = found.defaultPortionG;
    }
  }

  function addDraftIngredient() {
    const found = GOS_BASE_BASKET.find((item) => item.gosRef === selectedRef);
    const grams = Number(portionGrams);
    if (!found || !Number.isFinite(grams) || grams <= 0) return;

    draftIngredients = [
      ...draftIngredients,
      { gosRef: found.gosRef, name: found.name, grams: Math.round(grams) },
    ];
  }

  function removeDraftIngredient(index: number) {
    draftIngredients = draftIngredients.filter((_, idx) => idx !== index);
  }

  async function saveMeal(e: Event) {
    e.preventDefault();
    if (!owner) return;
    if (draftIngredients.length === 0 && !description.trim()) return;

    const autoDescription =
      description.trim() ||
      draftIngredients.map((item) => `${item.grams} g ${item.name}`).join(' + ');

    const hasComputed = computedPreview.items.length > 0;

    await services.records.put({
      recordId: crypto.randomUUID(),
      owner,
      updatedAt: Date.now(),
      kind: 'meal',
      at: Date.now(),
      mealType,
      description: autoDescription,
      tags: ['gos-basket'],
      items: hasComputed ? computedPreview.items : undefined,
      nutrition: hasComputed ? computedPreview.nutrition : undefined,
      nutritionSource: hasComputed ? computedPreview.nutritionSource : 'unknown',
      gosDataset: hasComputed ? computedPreview.gosDataset : undefined,
      origin: { app: 'orionhealth' },
    });

    draftIngredients = [];
    description = '';
    showForm = false;
  }

  async function deleteMeal(meal: MealLog) {
    await services.records.remove(meal.recordId);
  }

  async function handleSwalHealthImport(e: Event) {
    if (!owner) return;
    const input = e.currentTarget as HTMLInputElement;
    const file = input.files?.[0];
    if (!file) return;
    if (file.size > 5_000_000) {
      exchangeStatus = 'Archivo mayor de 5 MB rechazado.';
      input.value = '';
      return;
    }
    const text =
      typeof file.text === 'function' ? await file.text() : await new Response(file).text();
    const res = await importSwalHealthFile(text, services.records, owner);
    if (res.subject) lastSubject = res.subject;
    const errPart = res.errors.length > 0 ? ` · ${res.errors.length} error(es)` : '';
    const dupPart = res.skippedDuplicates > 0 ? ` · ${res.skippedDuplicates} duplicado(s)` : '';
    exchangeStatus = `Importación swal.health/v1: ${res.imported} registro(s) importado(s)${dupPart}${errPart}.`;
    input.value = '';
    await load();
  }

  function handleExportDietaryProfile() {
    const subject = lastSubject ?? `subj_${generateUlid()}`;
    lastSubject = subject;
    const expiresAt = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString();
    const json = exportDietaryProfileFile({
      subject,
      allergens: dailyBrief.zeroPhiDietaryContext.allergens,
      diets: [],
      targets: {
        kcalPerDay: dailyBrief.zeroPhiDietaryContext.targetKcalPerDay ?? undefined,
        proteinGPerDay: dailyBrief.zeroPhiDietaryContext.targetProteinGPerDay ?? undefined,
      },
      expiresAt,
    });
    lastExportedJson = json;
    if (typeof URL !== 'undefined' && typeof URL.createObjectURL === 'function') {
      const blob = new Blob([json], { type: 'application/json' });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = `orionhealth-dietary-profile-${todayIsoLocal()}.swalhealth.json`;
      a.click();
      URL.revokeObjectURL(url);
    }
    exchangeStatus = 'Perfil dietario cero PHI exportado (.swalhealth.json) listo para BioHuman / GOS.';
  }

  function mealTypeLabel(type?: MealType): string {
    switch (type) {
      case 'breakfast':
        return 'Desayuno';
      case 'lunch':
        return 'Almuerzo';
      case 'dinner':
        return 'Cena';
      case 'snack':
        return 'Snack';
      default:
        return 'Comida';
    }
  }
</script>

<div class="meals-tab" data-testid="meals-tab">
  <div class="header">
    <div>
      <h2>Comidas y balance diario</h2>
      <p class="subtitle">
        Canasta base verificada GOS (USDA FDC) · Modo L0 determinista (offline · cero PHI en nube)
      </p>
    </div>
    <div class="header-actions">
      <label class="secondary-btn file-btn" data-testid="import-swalhealth-label">
        Importar .swalhealth.json
        <input
          type="file"
          accept=".json,.swalhealth.json,application/json"
          data-testid="import-swalhealth-input"
          onchange={handleSwalHealthImport}
          hidden
        />
      </label>
      <button
        type="button"
        class="secondary-btn"
        data-testid="export-dietary-profile-btn"
        onclick={handleExportDietaryProfile}
      >
        Exportar perfil dietario (cero PHI)
      </button>
      <button
        type="button"
        class="primary-btn"
        data-testid="toggle-meal-form"
        onclick={() => (showForm = !showForm)}
      >
        {showForm ? 'Cancelar' : '+ Registrar comida'}
      </button>
    </div>
  </div>

  {#if exchangeStatus}
    <p class="exchange-status" data-testid="exchange-status" data-exported-json={lastExportedJson || undefined}>
      {exchangeStatus}
    </p>
  {/if}

  {#if showForm}
    <form class="meal-form" data-testid="meal-form" onsubmit={saveMeal}>
      <div class="row">
        <label>
          Momento
          <select bind:value={mealType} data-testid="meal-type-select">
            <option value="breakfast">Desayuno</option>
            <option value="lunch">Almuerzo</option>
            <option value="dinner">Cena</option>
            <option value="snack">Snack</option>
          </select>
        </label>

        <label class="grow">
          Descripción (opcional)
          <input
            type="text"
            placeholder="Ej. Huevos revueltos con avena"
            bind:value={description}
            data-testid="meal-description-input"
          />
        </label>
      </div>

      <div class="row ingredient-picker">
        <label class="grow">
          Ingrediente GOS verificado
          <select
            value={selectedRef}
            data-testid="gos-ingredient-select"
            onchange={(e) => handleSelectChange(e.currentTarget.value)}
          >
            {#each GOS_BASE_BASKET as item}
              <option value={item.gosRef}>
                {item.name} ({item.nutritionPer100g.protein_g} g prot / 100 g · {item.fdcId})
              </option>
            {/each}
          </select>
        </label>

        <label class="grams-field">
          Gramos
          <input
            type="number"
            min="1"
            max="2000"
            step="1"
            bind:value={portionGrams}
            data-testid="gos-grams-input"
          />
        </label>

        <button
          type="button"
          class="secondary-btn"
          data-testid="add-gos-ingredient-btn"
          onclick={addDraftIngredient}
        >
          Agregar
        </button>
      </div>

      {#if draftIngredients.length > 0}
        <ul class="draft-list" data-testid="draft-ingredients-list">
          {#each draftIngredients as item, i}
            <li>
              <span>{item.grams} g · {item.name}</span>
              <button
                type="button"
                class="remove-btn"
                onclick={() => removeDraftIngredient(i)}
                aria-label={`Quitar ${item.name}`}
              >
                ×
              </button>
            </li>
          {/each}
        </ul>

        <div class="macro-preview" data-testid="meal-macro-preview">
          <strong>Total estimado:</strong>
          <span>{computedPreview.nutrition.calories} kcal</span>
          <span>· Proteína: {computedPreview.nutrition.protein_g} g</span>
          <span>· Carbs: {computedPreview.nutrition.carbs_g} g</span>
          <span>· Grasa: {computedPreview.nutrition.fat_g} g</span>
          <span>· Fibra: {computedPreview.nutrition.fiber_g} g</span>
        </div>
      {/if}

      <div class="form-actions">
        <button
          type="submit"
          class="primary-btn"
          data-testid="save-meal-btn"
          disabled={draftIngredients.length === 0 && !description.trim()}
        >
          Guardar comida
        </button>
      </div>
    </form>
  {/if}

  <section class="agent-brief" data-testid="agent-daily-brief">
    <h3>Resumen del agente local (Capa 1 · L0)</h3>
    <div class="cards-grid">
      {#each dailyBrief.cards as card (card.id)}
        <article class={`brief-card severity-${card.severity}`} data-testid={`brief-card-${card.id}`}>
          <h4>{card.title}</h4>
          <ul>
            {#each card.bullets as bullet}
              <li>{bullet}</li>
            {/each}
          </ul>
        </article>
      {/each}
    </div>

    {#if dailyBrief.doctorQuestions.length > 0}
      <div class="doctor-questions">
        <h4>Preguntas útiles para tu médico</h4>
        <ul>
          {#each dailyBrief.doctorQuestions as q}
            <li>{q}</li>
          {/each}
        </ul>
      </div>
    {/if}
  </section>

  <section class="meals-history">
    <h3>Comidas registradas ({sortedMeals.length})</h3>
    {#if sortedMeals.length === 0}
      <p class="empty">Aún no has registrado comidas hoy.</p>
    {:else}
      <ul class="meal-list" data-testid="saved-meals-list">
        {#each sortedMeals as meal (meal.recordId)}
          <li class="meal-item">
            <div class="meal-main">
              <span class="meal-badge">{mealTypeLabel(meal.mealType)}</span>
              <strong>{meal.description}</strong>
              {#if meal.nutrition}
                <p class="meal-macros">
                  {meal.nutrition.calories} kcal · P {meal.nutrition.protein_g} g · C {meal.nutrition.carbs_g} g · G {meal.nutrition.fat_g} g
                </p>
              {/if}
            </div>
            <button
              type="button"
              class="remove-btn"
              onclick={() => deleteMeal(meal)}
              aria-label={`Eliminar ${meal.description}`}
            >
              Eliminar
            </button>
          </li>
        {/each}
      </ul>
    {/if}
  </section>
</div>

<style>
  .meals-tab {
    display: flex;
    flex-direction: column;
    gap: 1.25rem;
    font-family: var(--oh-font-sans);
    color: var(--oh-text);
  }

  .header {
    display: flex;
    justify-content: space-between;
    align-items: flex-start;
    gap: 1rem;
    flex-wrap: wrap;
  }

  .header h2 {
    margin: 0;
    font-size: 1.25rem;
  }

  .subtitle {
    margin: 0.25rem 0 0;
    font-size: 0.85rem;
    color: var(--oh-muted);
  }

  .primary-btn,
  .secondary-btn {
    border: none;
    border-radius: var(--oh-radius);
    padding: 0.55rem 1rem;
    cursor: pointer;
    font-weight: 600;
  }

  .primary-btn {
    background: var(--oh-accent, #2563eb);
    color: #fff;
  }

  .primary-btn:disabled {
    opacity: 0.5;
    cursor: not-allowed;
  }

  .header-actions {
    display: flex;
    gap: 0.5rem;
    flex-wrap: wrap;
    align-items: center;
  }

  .secondary-btn {
    background: transparent;
    border: 1px solid var(--oh-muted);
    color: var(--oh-text);
    align-self: flex-end;
    font-size: 0.85rem;
  }

  .file-btn {
    display: inline-flex;
    align-items: center;
  }

  .exchange-status {
    margin: 0;
    padding: 0.6rem 0.85rem;
    border-radius: var(--oh-radius);
    border: 1px solid var(--oh-accent, #2563eb);
    font-size: 0.85rem;
  }

  .meal-form {
    display: flex;
    flex-direction: column;
    gap: 0.9rem;
    padding: 1rem;
    border: 1px solid var(--oh-muted);
    border-radius: var(--oh-radius);
  }

  .row {
    display: flex;
    gap: 0.75rem;
    flex-wrap: wrap;
  }

  .row label {
    display: flex;
    flex-direction: column;
    gap: 0.3rem;
    font-size: 0.85rem;
  }

  .grow {
    flex: 1 1 220px;
  }

  .grams-field {
    width: 110px;
  }

  input,
  select {
    padding: 0.45rem 0.6rem;
    border: 1px solid var(--oh-muted);
    border-radius: var(--oh-radius);
    background: transparent;
    color: var(--oh-text);
  }

  .draft-list {
    list-style: none;
    padding: 0;
    margin: 0;
    display: flex;
    flex-direction: column;
    gap: 0.35rem;
  }

  .draft-list li {
    display: flex;
    justify-content: space-between;
    align-items: center;
    padding: 0.35rem 0.6rem;
    border: 1px solid var(--oh-muted);
    border-radius: var(--oh-radius);
    font-size: 0.9rem;
  }

  .macro-preview {
    display: flex;
    flex-wrap: wrap;
    gap: 0.5rem;
    font-size: 0.9rem;
    padding: 0.6rem 0.75rem;
    border-radius: var(--oh-radius);
    border: 1px dashed var(--oh-muted);
  }

  .cards-grid {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(240px, 1fr));
    gap: 0.75rem;
  }

  .brief-card {
    padding: 0.85rem;
    border: 1px solid var(--oh-muted);
    border-radius: var(--oh-radius);
  }

  .brief-card h4 {
    margin: 0 0 0.5rem;
    font-size: 0.95rem;
  }

  .brief-card ul,
  .doctor-questions ul {
    margin: 0;
    padding-left: 1.15rem;
    font-size: 0.88rem;
  }

  .severity-warning {
    border-color: #d97706;
  }

  .severity-clinical-caution,
  .severity-red-flag {
    border-color: #dc2626;
  }

  .meal-list {
    list-style: none;
    padding: 0;
    margin: 0;
    display: flex;
    flex-direction: column;
    gap: 0.5rem;
  }

  .meal-item {
    display: flex;
    justify-content: space-between;
    align-items: center;
    gap: 0.75rem;
    padding: 0.7rem;
    border: 1px solid var(--oh-muted);
    border-radius: var(--oh-radius);
  }

  .meal-badge {
    display: inline-block;
    font-size: 0.75rem;
    padding: 0.1rem 0.45rem;
    border-radius: 999px;
    border: 1px solid var(--oh-muted);
    margin-right: 0.45rem;
  }

  .meal-macros,
  .empty {
    margin: 0.25rem 0 0;
    font-size: 0.85rem;
    color: var(--oh-muted);
  }

  .remove-btn {
    background: none;
    border: 1px solid var(--oh-muted);
    color: var(--oh-text);
    border-radius: var(--oh-radius);
    padding: 0.25rem 0.55rem;
    cursor: pointer;
    font-size: 0.8rem;
  }
</style>
