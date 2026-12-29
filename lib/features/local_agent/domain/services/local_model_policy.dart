import '../entities/local_model_descriptor.dart';

/// Pure domain policy resolving local LLM eligibility by device RAM tier
/// according to ADR-ORION-003.
class LocalModelPolicy {
  /// Minimum physical RAM in MB for Tier 1 (Gemma 4 E2B).
  static const int tier1MinRamMb = 6144;

  /// Minimum physical RAM in MB for Tier 2 (MedGemma 2 E4B .litertlm).
  static const int tier2MinRamMb = 12288;

  /// Resolve the device hardware tier from total physical RAM in MB.
  static DeviceRamTier resolveTier(
    int totalRamMb, {
    bool isDesktop = false,
  }) {
    if (isDesktop) return DeviceRamTier.tier3Desktop;
    if (totalRamMb >= tier2MinRamMb) return DeviceRamTier.tier2Flagship;
    if (totalRamMb >= tier1MinRamMb) return DeviceRamTier.tier1MidRange;
    return DeviceRamTier.tier0Deterministic;
  }

  /// Whether [model] can safely run on a device with [totalRamMb] physical RAM.
  static bool isCompatible(LocalModelDescriptor model, int totalRamMb) {
    return totalRamMb >= model.minRamMb;
  }

  /// Whether [freeDiskMb] satisfies the >= 1.5x download safety margin of [model].
  static bool hasSufficientDisk(LocalModelDescriptor model, int freeDiskMb) {
    return freeDiskMb >= model.requiredDiskMb;
  }

  /// Return all catalog models compatible with [totalRamMb], optionally filtering
  /// out HAI-DEF models when [includeHaiDef] is false.
  static List<LocalModelDescriptor> eligibleModels(
    int totalRamMb, {
    bool includeHaiDef = true,
  }) {
    return kAvailableLocalModels.where((model) {
      if (!isCompatible(model, totalRamMb)) return false;
      if (!includeHaiDef && model.requiresTermsAcceptance) return false;
      return true;
    }).toList(growable: false);
  }

  /// Recommend the primary ADR-ORION-003 model for the device tier.
  ///
  /// Returns `null` for Tier 0 (< 6 GB RAM) so the app remains on deterministic
  /// Layer 1 without forcing an unstable local LLM download.
  static LocalModelDescriptor? recommendedModelFor(
    int totalRamMb, {
    bool isDesktop = false,
    bool haiDefAccepted = false,
  }) {
    final tier = resolveTier(totalRamMb, isDesktop: isDesktop);
    switch (tier) {
      case DeviceRamTier.tier0Deterministic:
        return null;
      case DeviceRamTier.tier1MidRange:
        return lookupById('gemma-4-e2b');
      case DeviceRamTier.tier2Flagship:
      case DeviceRamTier.tier3Desktop:
        if (haiDefAccepted) {
          return lookupById('medgemma-2-e4b');
        }
        return lookupById('gemma-4-e2b');
    }
  }

  /// Look up a built-in model descriptor by exact [modelId], or `null` if unknown.
  static LocalModelDescriptor? lookupById(String? modelId) {
    if (modelId == null || modelId.isEmpty) return null;
    for (final model in kAvailableLocalModels) {
      if (model.id == modelId) return model;
    }
    return null;
  }
}
