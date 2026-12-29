import 'package:flutter_test/flutter_test.dart';
import 'package:orionhealth_health/features/local_agent/domain/entities/local_model_descriptor.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/local_model_policy.dart';

void main() {
  group('LocalModelPolicy (ADR-ORION-003)', () {
    test('resolveTier maps mobile RAM thresholds accurately', () {
      expect(
        LocalModelPolicy.resolveTier(4096),
        DeviceRamTier.tier0Deterministic,
      );
      expect(
        LocalModelPolicy.resolveTier(6144),
        DeviceRamTier.tier1MidRange,
      );
      expect(
        LocalModelPolicy.resolveTier(8192),
        DeviceRamTier.tier1MidRange,
      );
      expect(
        LocalModelPolicy.resolveTier(12288),
        DeviceRamTier.tier2Flagship,
      );
      expect(
        LocalModelPolicy.resolveTier(8192, isDesktop: true),
        DeviceRamTier.tier3Desktop,
      );
    });

    test('isCompatible enforces physical RAM floors for Gemma 4 E2B and MedGemma 2 E4B', () {
      final gemma4 = LocalModelPolicy.lookupById('gemma-4-e2b')!;
      final medgemma15 = LocalModelPolicy.lookupById('medgemma-1.5-4b')!;
      final medgemma2 = LocalModelPolicy.lookupById('medgemma-2-e4b')!;

      // 4 GB phone: neither Gemma 4 E2B nor MedGemma fits
      expect(LocalModelPolicy.isCompatible(gemma4, 4096), isFalse);
      expect(LocalModelPolicy.isCompatible(medgemma15, 4096), isFalse);
      expect(LocalModelPolicy.isCompatible(medgemma2, 4096), isFalse);

      // 6 GB phone: Gemma 4 E2B fits; MedGemma does not
      expect(LocalModelPolicy.isCompatible(gemma4, 6144), isTrue);
      expect(LocalModelPolicy.isCompatible(medgemma15, 6144), isFalse);
      expect(LocalModelPolicy.isCompatible(medgemma2, 6144), isFalse);

      // 8 GB phone: Gemma 4 E2B and MedGemma 1.5 4B fit; MedGemma 2 E4B does not
      expect(LocalModelPolicy.isCompatible(gemma4, 8192), isTrue);
      expect(LocalModelPolicy.isCompatible(medgemma15, 8192), isTrue);
      expect(LocalModelPolicy.isCompatible(medgemma2, 8192), isFalse);

      // 12 GB flagship: all mobile models fit
      expect(LocalModelPolicy.isCompatible(gemma4, 12288), isTrue);
      expect(LocalModelPolicy.isCompatible(medgemma15, 12288), isTrue);
      expect(LocalModelPolicy.isCompatible(medgemma2, 12288), isTrue);
    });

    test('eligibleModels filters out HAI-DEF models when includeHaiDef is false', () {
      final withHaiDef = LocalModelPolicy.eligibleModels(12288, includeHaiDef: true);
      final withoutHaiDef = LocalModelPolicy.eligibleModels(12288, includeHaiDef: false);

      expect(withHaiDef.any((m) => m.id == 'medgemma-2-e4b'), isTrue);
      expect(withoutHaiDef.any((m) => m.requiresTermsAcceptance), isFalse);
      expect(withoutHaiDef.any((m) => m.id == 'gemma-4-e2b'), isTrue);
    });

    test('recommendedModelFor defaults to null on Tier 0 and respects HAI-DEF opt-in on Tier 2', () {
      expect(LocalModelPolicy.recommendedModelFor(4096), isNull);
      expect(LocalModelPolicy.recommendedModelFor(6144)?.id, 'gemma-4-e2b');
      expect(
        LocalModelPolicy.recommendedModelFor(12288, haiDefAccepted: false)?.id,
        'gemma-4-e2b',
      );
      expect(
        LocalModelPolicy.recommendedModelFor(12288, haiDefAccepted: true)?.id,
        'medgemma-2-e4b',
      );
    });

    test('hasSufficientDisk enforces requiredDiskMb safety margin', () {
      final medgemma2 = LocalModelPolicy.lookupById('medgemma-2-e4b')!;
      expect(LocalModelPolicy.hasSufficientDisk(medgemma2, 5000), isFalse);
      expect(LocalModelPolicy.hasSufficientDisk(medgemma2, 7200), isTrue);
    });
  });
}
