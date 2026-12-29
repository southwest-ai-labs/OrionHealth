import 'package:flutter_test/flutter_test.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/red_flag_router.dart';

void main() {
  group('RedFlagRouter (ADR-ORION-002)', () {
    test('triggers on urgent chest pain or severe dyspnea', () {
      final res = evaluateRedFlags(
        'Tengo dolor de pecho fuerte y no puedo respirar bien',
      );
      expect(res.triggered, isTrue);
      expect(res.reasons, containsAll(['chest-pain', 'severe-dyspnea']));
      expect(res.guidance, contains('urgencias'));
    });

    test('does not trigger on routine nutrition or exercise queries', () {
      final res = evaluateRedFlags(
        'Desayuné 3 huevos con avena y entrené fuerza 45 minutos',
      );
      expect(res.triggered, isFalse);
      expect(res.reasons, isEmpty);
      expect(res.guidance, isEmpty);
    });
  });
}
