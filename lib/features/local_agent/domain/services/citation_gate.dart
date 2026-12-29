/// ADR-ORION-002 CitationGate (fail-closed):
/// Verifies every numeric claim (doses, compound denominators like mg/kg/day vs mg/kg/h,
/// concentrations like mg/dL vs mg/L, energy/anthropometry like kcal/cm, percentages,
/// durations, vital thresholds) against the retrieved literal corpus snippets.
class CitationGateResult {
  const CitationGateResult({
    required this.ok,
    required this.claims,
    required this.ungrounded,
  });

  final bool ok;
  final List<String> claims;
  final List<String> ungrounded;
}

final RegExp _numericClaimRe = RegExp(
  r'\b\d+(?:[.,]\d+)?(?:\s*(?:%|(?:kcal|cm|mcg|µg|mg|g|kg|mL|ml|L|UI|IU|mmol|mEq|mmHg|bpm|°C)(?:\/(?:kg|m2|dL|dl|L|mL|ml|day|día|días|h|hr|hora|min))?(?:\/(?:day|día|días|h|hr|hora|min))?|(?:horas?|días?|semanas?|meses|años|days?|hours?|weeks?|months?)))(?=$|[\s.,;:!?)\]])',
  caseSensitive: false,
);

String _normalizeClaim(String raw) {
  return raw
      .trim()
      .toLowerCase()
      .replaceAll(',', '.')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'\s*/\s*'), '/');
}

List<String> extractNumericClaims(String text) {
  final matches = _numericClaimRe.allMatches(text);
  final seen = <String>{};
  final result = <String>[];
  for (final match in matches) {
    final normalized = _normalizeClaim(match.group(0)!);
    if (seen.add(normalized)) {
      result.add(normalized);
    }
  }
  return List.unmodifiable(result);
}

/// Fail-closed verification: returns `ok: false` if ANY numeric claim+unit in `generated`
/// does not appear with the exact same normalized value and unit in `corpusSnippets`.
CitationGateResult verifyCitations(
  String generated,
  List<String> corpusSnippets,
) {
  final claims = extractNumericClaims(generated);
  if (claims.isEmpty) {
    return const CitationGateResult(ok: true, claims: [], ungrounded: []);
  }
  final corpusClaims = <String>{};
  for (final snippet in corpusSnippets) {
    corpusClaims.addAll(extractNumericClaims(snippet));
  }
  final ungrounded = List<String>.unmodifiable(
    claims.where((c) => !corpusClaims.contains(c)),
  );
  return CitationGateResult(
    ok: ungrounded.isEmpty,
    claims: claims,
    ungrounded: ungrounded,
  );
}
