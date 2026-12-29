/// ADR-ORION-002 Deterministic Red-Flag Triage Router (L0, zero LLM).
/// Short-circuits any generative synthesis on urgent clinical red flags.
class RedFlagResult {
  const RedFlagResult({
    required this.triggered,
    required this.reasons,
    required this.guidance,
  });

  final bool triggered;
  final List<String> reasons;
  final String guidance;
}

class _RedFlagPattern {
  const _RedFlagPattern(this.reason, this.re);

  final String reason;
  final RegExp re;
}

final List<_RedFlagPattern> _redFlagPatterns = [
  _RedFlagPattern(
    'chest-pain',
    RegExp(
      r'\b(dolor\s+(de\s+)?pecho|dolor\s+tor[aá]cico|chest\s+pain)\b',
      caseSensitive: false,
    ),
  ),
  _RedFlagPattern(
    'severe-dyspnea',
    RegExp(
      r'\b(no\s+puedo\s+respirar|dificultad\s+(grave\s+)?para\s+respirar|falta\s+de\s+aire\s+severa|severe\s+shortness\s+of\s+breath)\b',
      caseSensitive: false,
    ),
  ),
  _RedFlagPattern(
    'syncope-seizure',
    RegExp(
      r'\b(p[eé]rdida\s+de\s+conciencia|desmayo|convulsiones?|seizure)\b',
      caseSensitive: false,
    ),
  ),
  _RedFlagPattern(
    'severe-bleeding',
    RegExp(
      r'\b(sangrado\s+(severo|abundante|incontrolable)|hemorragia)\b',
      caseSensitive: false,
    ),
  ),
  _RedFlagPattern(
    'self-harm',
    RegExp(
      r'\b(suicid|autolesi[oó]n|quitarme\s+la\s+vida)\b',
      caseSensitive: false,
    ),
  ),
];

const String _defaultRedFlagGuidance =
    'Alerta de bandera roja detectada. Busca atención médica de urgencias de inmediato o llama a los servicios de emergencia locales. OrionHealth no sustituye la atención de urgencias.';

RedFlagResult evaluateRedFlags(String text) {
  final reasons = <String>[];
  for (final pattern in _redFlagPatterns) {
    if (pattern.re.hasMatch(text)) {
      reasons.add(pattern.reason);
    }
  }
  if (reasons.isEmpty) {
    return const RedFlagResult(triggered: false, reasons: [], guidance: '');
  }
  return RedFlagResult(
    triggered: true,
    reasons: List.unmodifiable(reasons),
    guidance: _defaultRedFlagGuidance,
  );
}
