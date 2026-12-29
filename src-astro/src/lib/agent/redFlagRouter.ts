/**
 * ADR-ORION-002 Deterministic Red-Flag Triage Router (L0, zero LLM).
 * Short-circuits any generative synthesis on urgent clinical red flags.
 */

export interface RedFlagResult {
  triggered: boolean;
  reasons: string[];
  guidance: string;
}

const RED_FLAG_PATTERNS: Array<{ reason: string; re: RegExp }> = [
  { reason: 'chest-pain', re: /\b(dolor\s+(de\s+)?pecho|dolor\s+tor[aá]cico|chest\s+pain)\b/i },
  { reason: 'severe-dyspnea', re: /\b(no\s+puedo\s+respirar|dificultad\s+(grave\s+)?para\s+respirar|falta\s+de\s+aire\s+severa|severe\s+shortness\s+of\s+breath)\b/i },
  { reason: 'syncope-seizure', re: /\b(p[eé]rdida\s+de\s+conciencia|desmayo|convulsiones?|seizure)\b/i },
  { reason: 'severe-bleeding', re: /\b(sangrado\s+(severo|abundante|incontrolable)|hemorragia)\b/i },
  { reason: 'self-harm', re: /\b(suicid|autolesi[oó]n|quitarme\s+la\s+vida)\b/i },
];

export function evaluateRedFlags(text: string): RedFlagResult {
  const reasons: string[] = [];
  for (const p of RED_FLAG_PATTERNS) {
    if (p.re.test(text)) reasons.push(p.reason);
  }
  if (reasons.length === 0) {
    return { triggered: false, reasons: [], guidance: '' };
  }
  return {
    triggered: true,
    reasons,
    guidance:
      'Alerta de bandera roja detectada. Busca atención médica de urgencias de inmediato o llama a los servicios de emergencia locales. OrionHealth no sustituye la atención de urgencias.',
  };
}
