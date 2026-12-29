/**
 * ADR-ORION-002 CitationGate (fail-closed):
 * Verifies every numeric claim (doses, compound denominators like mg/kg/day vs mg/kg/h,
 * concentrations like mg/dL vs mg/L, percentages, durations, vital thresholds)
 * against the retrieved literal corpus snippets.
 */

export interface CitationGateResult {
  ok: boolean;
  claims: string[];
  ungrounded: string[];
}

// Captures numbers optionally followed by compound units (e.g. 5 mg/kg/day, 120 mg/dL, 15%, 14 días)
const NUMERIC_CLAIM_RE =
  /\b\d+(?:[.,]\d+)?(?:\s*(?:%|(?:mcg|µg|mg|g|kg|mL|ml|L|UI|IU|mmol|mEq|mmHg|bpm|°C)(?:\/(?:kg|m2|dL|dl|L|mL|ml|day|día|días|h|hr|hora|min))?(?:\/(?:day|día|días|h|hr|hora|min))?|(?:horas?|días?|semanas?|meses|años|days?|hours?|weeks?|months?)))(?=$|[\s.,;:!?)\]])/gi;

function normalizeClaim(raw: string): string {
  return raw
    .trim()
    .toLowerCase()
    .replace(/,/g, '.')
    .replace(/\s+/g, ' ')
    .replace(/\s*\/\s*/g, '/');
}

export function extractNumericClaims(text: string): string[] {
  const matches = text.match(NUMERIC_CLAIM_RE) ?? [];
  return [...new Set(matches.map(normalizeClaim))];
}

/**
 * Fail-closed verification: returns `ok: false` if ANY numeric claim+unit in `generated`
 * does not appear with the exact same normalized value and unit in `corpusSnippets`.
 */
export function verifyCitations(generated: string, corpusSnippets: string[]): CitationGateResult {
  const claims = extractNumericClaims(generated);
  if (claims.length === 0) {
    return { ok: true, claims: [], ungrounded: [] };
  }
  const corpusClaims = new Set<string>();
  for (const snippet of corpusSnippets) {
    for (const c of extractNumericClaims(snippet)) {
      corpusClaims.add(c);
    }
  }
  const ungrounded = claims.filter((c) => !corpusClaims.has(c));
  return {
    ok: ungrounded.length === 0,
    claims,
    ungrounded,
  };
}
