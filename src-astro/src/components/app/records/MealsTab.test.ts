import { afterEach, describe, expect, it } from 'vitest';
import { flushSync, mount, unmount } from 'svelte';
import { setServices } from '../../../lib/contracts/services';
import { createMockServices } from '../../../lib/contracts/mock';
import MealsTab from './MealsTab.svelte';

let app: Record<string, unknown> | null = null;

afterEach(() => {
  if (app) unmount(app);
  app = null;
  document.body.innerHTML = '';
});

describe('MealsTab', () => {
  it('renders deterministic L0 daily brief and lets the user log a GOS-computed meal', async () => {
    const services = createMockServices(0);
    setServices(services);
    await services.vault.create('Test Vault');
    app = mount(MealsTab, { target: document.body });
    flushSync();

    expect(document.querySelector('[data-testid="meals-tab"]')).not.toBeNull();
    expect(document.querySelector('[data-testid="agent-daily-brief"]')).not.toBeNull();

    const toggleBtn = document.querySelector<HTMLButtonElement>('[data-testid="toggle-meal-form"]');
    expect(toggleBtn).not.toBeNull();
    toggleBtn?.click();
    flushSync();

    // Add default selected ingredient (Huevo, 50g)
    const addBtn = document.querySelector<HTMLButtonElement>('[data-testid="add-gos-ingredient-btn"]');
    addBtn?.click();
    flushSync();

    const preview = document.querySelector('[data-testid="meal-macro-preview"]');
    expect(preview?.textContent).toContain('72 kcal');
    expect(preview?.textContent).toContain('6.3 g');

    const form = document.querySelector<HTMLFormElement>('[data-testid="meal-form"]');
    form?.dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }));
    await new Promise((r) => setTimeout(r, 0));
    flushSync();

    const owner = services.vault.memberId();
    expect(owner).not.toBeNull();
    const savedMeals = await services.records.list('meal', owner!);
    expect(savedMeals.length).toBeGreaterThanOrEqual(1);
    const latest = savedMeals[savedMeals.length - 1];
    expect(latest?.nutritionSource).toBe('computed');
    expect(latest?.items?.[0]?.ref).toBe('gos:ingredient:proteins/huevo');
    expect(latest?.nutrition?.protein_g).toBeCloseTo(6.3, 1);
  });

  it('imports a BioHuman .swalhealth.json bundle and exports a zero-PHI dietary-profile', async () => {
    const services = createMockServices(0);
    setServices(services);
    await services.vault.create('Test Vault');
    const owner = services.vault.memberId()!;

    // Seed a clinical condition to verify it NEVER leaks into exported dietary-profile
    await services.records.put({
      recordId: 'cond-1',
      owner,
      updatedAt: Date.now(),
      kind: 'condition',
      name: 'Hipertensión arterial',
      icd10: 'I10',
    });

    app = mount(MealsTab, { target: document.body });
    flushSync();

    const bundle = JSON.stringify([
      {
        schema: 'swal.health/v1/workout-session',
        id: '01J00000000000000000000011',
        subject: 'subj_01J00000000000000000000099',
        createdAt: '2026-12-28T16:00:00Z',
        source: { app: 'training', version: '0.1.0' },
        data: {
          startedAt: '2026-12-28T15:00:00Z',
          endedAt: '2026-12-28T15:50:00Z',
          exercises: [{ ref: 'wg:barbell-squat', sets: [{ reps: 8, weightKg: 60 }] }],
          energy: { kcal: 340, method: 'met-estimate' },
        },
      },
      {
        schema: 'swal.health/v1/bodyweight-log',
        id: '01J00000000000000000000012',
        subject: 'subj_01J00000000000000000000099',
        createdAt: '2026-12-28T12:00:00Z',
        source: { app: 'training', version: '0.1.0' },
        data: {
          entries: [{ date: '2026-12-28', weightKg: 74.5 }],
        },
      },
    ]);

    const fileInput = document.querySelector<HTMLInputElement>('[data-testid="import-swalhealth-input"]');
    expect(fileInput).not.toBeNull();
    const fakeFile = new File([bundle], 'biohuman.swalhealth.json', { type: 'application/json' });
    Object.defineProperty(fileInput!, 'files', { value: [fakeFile], configurable: true });
    fileInput!.dispatchEvent(new Event('change', { bubbles: true }));
    await new Promise((r) => setTimeout(r, 10));
    flushSync();

    const status = document.querySelector('[data-testid="exchange-status"]');
    expect(status?.textContent).toContain('2 registro(s) importado(s)');

    const importedWorkouts = await services.records.list('workout', owner);
    const importedVitals = await services.records.list('vital', owner);
    expect(importedWorkouts.some((w) => w.energy?.kcal === 340)).toBe(true);
    expect(importedVitals.some((v) => v.type === 'weight' && v.value === 74.5)).toBe(true);

    // Export zero-PHI dietary-profile
    const exportBtn = document.querySelector<HTMLButtonElement>('[data-testid="export-dietary-profile-btn"]');
    expect(exportBtn).not.toBeNull();
    exportBtn!.click();
    flushSync();

    const exportedRaw = document.querySelector('[data-testid="exchange-status"]')?.getAttribute('data-exported-json');
    expect(exportedRaw).toBeTruthy();
    expect(exportedRaw).toContain('swal.health/v1/dietary-profile');
    expect(exportedRaw).toContain('subj_01J00000000000000000000099');
    expect(exportedRaw).not.toContain('Hipertensión');
    expect(exportedRaw).not.toContain('I10');
  });
});
