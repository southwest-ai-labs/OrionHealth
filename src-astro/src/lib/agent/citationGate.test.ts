import { describe, it, expect } from 'vitest';
import { verifyCitations } from './citationGate';

describe('CitationGate (ADR-ORION-002 fail-closed)', () => {
  it('accepts grounded compound dose and concentration claims', () => {
    const corpus = ['La dosis estándar documentada es 5 mg/kg/day y glucosa basal 95 mg/dL en 14 días (12%).'];
    const gen = 'El corpus indica 5 mg/kg/day, glucosa de 95 mg/dL y seguimiento a 14 días (12%).';
    expect(verifyCitations(gen, corpus).ok).toBe(true);
  });

  it('rejects compound denominator mismatch (mg/kg/h vs mg/kg/day)', () => {
    const corpus = ['Dosis de referencia: 5 mg/kg/day.'];
    const gen = 'Administrar 5 mg/kg/h según el protocolo.';
    const res = verifyCitations(gen, corpus);
    expect(res.ok).toBe(false);
    expect(res.ungrounded).toContain('5 mg/kg/h');
  });

  it('rejects concentration unit mismatch (mg/L vs mg/dL)', () => {
    const corpus = ['Glucosa en ayunas de 120 mg/dL.'];
    const gen = 'El valor registrado fue 120 mg/L.';
    const res = verifyCitations(gen, corpus);
    expect(res.ok).toBe(false);
    expect(res.ungrounded).toContain('120 mg/l');
  });

  it('rejects hallucinated prevalence percentage', () => {
    const corpus = ['La resolución espontánea ocurre en 7 días.'];
    const gen = 'El 42% de los casos se resuelven en 7 días.';
    const res = verifyCitations(gen, corpus);
    expect(res.ok).toBe(false);
    expect(res.ungrounded).toContain('42%');
  });

  it('passes non-numeric narrative text', () => {
    expect(verifyCitations('Consulta con tu médico de cabecera.', []).ok).toBe(true);
  });
});
