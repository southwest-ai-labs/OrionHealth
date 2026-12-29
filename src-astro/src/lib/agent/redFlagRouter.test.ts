import { describe, it, expect } from 'vitest';
import { evaluateRedFlags } from './redFlagRouter';

describe('RedFlagRouter (ADR-ORION-002 L0 deterministic)', () => {
  it('triggers urgent guidance on chest pain and dyspnea', () => {
    const res = evaluateRedFlags('Tengo dolor de pecho fuerte y no puedo respirar');
    expect(res.triggered).toBe(true);
    expect(res.reasons).toEqual(['chest-pain', 'severe-dyspnea']);
    expect(res.guidance).toContain('urgencias');
  });

  it('does not trigger on routine questions', () => {
    const res = evaluateRedFlags('¿Cómo preparar mis preguntas para el control anual?');
    expect(res.triggered).toBe(false);
    expect(res.reasons).toHaveLength(0);
  });
});
