import 'package:flutter_test/flutter_test.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/citation_gate.dart';

void main() {
  group('CitationGate (ADR-ORION-002)', () {
    test('approves grounded numeric claims including compound units', () {
      const corpus = [
        'Meta diaria de proteína: 98 g (1.4 g/kg/día).',
        'Glucosa en ayunas: 95 mg/dL. Dosis máxima: 5 mg/kg/day.',
      ];
      final res = verifyCitations(
        'Tu meta es 98 g (1.4 g/kg/día) con glucosa en 95 mg/dL y tope de 5 mg/kg/day.',
        corpus,
      );
      expect(res.ok, isTrue);
      expect(res.ungrounded, isEmpty);
    });

    test('rejects denominator swap (mg/kg/h vs mg/kg/day)', () {
      const corpus = ['Dosis de referencia: 5 mg/kg/day.'];
      final res = verifyCitations('Administrar 5 mg/kg/h.', corpus);
      expect(res.ok, isFalse);
      expect(res.ungrounded, contains('5 mg/kg/h'));
    });

    test('rejects concentration unit swap (mg/L vs mg/dL)', () {
      const corpus = ['Glucosa registrada: 120 mg/dL.'];
      final res = verifyCitations('Glucosa registrada: 120 mg/L.', corpus);
      expect(res.ok, isFalse);
      expect(res.ungrounded, contains('120 mg/l'));
    });

    test('rejects hallucinated energy or anthropometry values', () {
      const corpus = ['Gasto energético total estimado: 2200 kcal.'];
      final res = verifyCitations(
        'Gasto estimado de 2500 kcal y pantorrilla de 32 cm.',
        corpus,
      );
      expect(res.ok, isFalse);
      expect(res.ungrounded, containsAll(['2500 kcal', '32 cm']));
    });

    test('approves prose without numeric claims', () {
      final res = verifyCitations(
        'Consulta a tu médico para revisar estos registros.',
        const [],
      );
      expect(res.ok, isTrue);
      expect(res.claims, isEmpty);
    });
  });
}
