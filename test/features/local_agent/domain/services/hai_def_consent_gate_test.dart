import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/hai_def_consent_gate.dart';

void main() {
  group('InMemoryHaiDefConsentGate', () {
    test('defaults to not accepted (fail-closed)', () async {
      final gate = InMemoryHaiDefConsentGate();
      expect(await gate.isAccepted(), isFalse);
      expect(await gate.isAccepted(modelId: 'medgemma-2-e4b'), isFalse);
      expect(await gate.getRecord(), isNull);
    });

    test('records acceptance per model and enforces terms version', () async {
      final gate = InMemoryHaiDefConsentGate();
      await gate.recordAcceptance(modelId: 'medgemma-2-e4b');

      expect(await gate.isAccepted(), isTrue);
      expect(await gate.isAccepted(modelId: 'medgemma-2-e4b'), isTrue);
      expect(await gate.isAccepted(modelId: 'medgemma-1.5-4b'), isFalse);
      expect(
        await gate.isAccepted(
          modelId: 'medgemma-2-e4b',
          termsVersion: 'haidef-2027-01',
        ),
        isFalse,
      );
    });

    test('revokeAll clears stored consent', () async {
      final gate = InMemoryHaiDefConsentGate();
      await gate.recordAcceptance(modelId: 'medgemma-2-e4b');
      await gate.revokeAll();

      expect(await gate.isAccepted(modelId: 'medgemma-2-e4b'), isFalse);
      expect(await gate.getRecord(), isNull);
    });
  });

  group('SharedPrefsHaiDefConsentGate', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('persists and reloads non-PHI HAI-DEF acceptance', () async {
      final gate = SharedPrefsHaiDefConsentGate();
      expect(await gate.isAccepted(modelId: 'medgemma-2-e4b'), isFalse);

      await gate.recordAcceptance(modelId: 'medgemma-2-e4b');

      final secondReader = SharedPrefsHaiDefConsentGate();
      expect(await secondReader.isAccepted(modelId: 'medgemma-2-e4b'), isTrue);
      final record = await secondReader.getRecord();
      expect(record, isNotNull);
      expect(record!.termsVersion, kCurrentHaiDefTermsVersion);
      expect(record.modelIds, contains('medgemma-2-e4b'));

      await secondReader.revokeAll();
      expect(await secondReader.isAccepted(modelId: 'medgemma-2-e4b'), isFalse);
    });
  });
}
