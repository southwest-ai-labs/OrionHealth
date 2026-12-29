enum ModelType {
  gemmaIt,
  qwen,
  deepSeek,
  llama,
}

/// License governing redistribution and runtime opt-in requirements (ADR-ORION-003).
enum ModelLicenseType {
  apache2,
  haiDef,
  mit,
  custom,
}

/// Hardware tier derived from total device RAM and platform (ADR-ORION-003).
enum DeviceRamTier {
  tier0Deterministic,
  tier1MidRange,
  tier2Flagship,
  tier3Desktop,
}

/// Canonical Health AI Developer Foundations (HAI-DEF) Terms of Use URL.
const String kHaiDefTermsUrl =
    'https://developers.google.com/health-ai-developer-foundations/terms';

class LocalModelDescriptor {
  final String id;
  final String displayName;
  final ModelType modelType;
  final String sizeLabel;

  /// Minimum total physical device RAM in MB required to load this model safely.
  final int minRamMb;

  /// Estimated runtime memory footprint in MB when loaded in LiteRT-LM.
  final int estimatedFootprintMb;

  /// Minimum free disk space in MB required for safe download/extraction (>= 1.5x).
  final int requiredDiskMb;

  final DeviceRamTier tier;
  final ModelLicenseType licenseType;
  final String? termsUrl;
  final String? sha256;
  final String url;

  /// Whether the user must explicitly accept license terms (e.g. HAI-DEF)
  /// before downloading or executing this model.
  bool get requiresTermsAcceptance => licenseType == ModelLicenseType.haiDef;

  const LocalModelDescriptor({
    required this.id,
    required this.displayName,
    required this.modelType,
    required this.sizeLabel,
    required this.minRamMb,
    required this.url,
    this.estimatedFootprintMb = 1024,
    this.requiredDiskMb = 1024,
    this.tier = DeviceRamTier.tier1MidRange,
    this.licenseType = ModelLicenseType.apache2,
    this.termsUrl,
    this.sha256,
  });
}

/// Built-in catalog of supported local models (ADR-ORION-003).
const List<LocalModelDescriptor> kAvailableLocalModels = [
  LocalModelDescriptor(
    id: 'gemma-3-270m',
    displayName: 'Gemma 3 270M',
    modelType: ModelType.gemmaIt,
    sizeLabel: '270MB',
    minRamMb: 2048,
    estimatedFootprintMb: 400,
    requiredDiskMb: 450,
    tier: DeviceRamTier.tier1MidRange,
    licenseType: ModelLicenseType.apache2,
    url: 'https://huggingface.co/google/gemma-3-270m-it/resolve/main/model.bin',
  ),
  LocalModelDescriptor(
    id: 'qwen3-0.6b',
    displayName: 'Qwen3 0.6B',
    modelType: ModelType.qwen,
    sizeLabel: '600MB',
    minRamMb: 3072,
    estimatedFootprintMb: 800,
    requiredDiskMb: 950,
    tier: DeviceRamTier.tier1MidRange,
    licenseType: ModelLicenseType.apache2,
    url: 'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct/resolve/main/model.bin',
  ),
  LocalModelDescriptor(
    id: 'deepseek-r1',
    displayName: 'DeepSeek R1',
    modelType: ModelType.deepSeek,
    sizeLabel: '1.7GB',
    minRamMb: 4096,
    estimatedFootprintMb: 1800,
    requiredDiskMb: 2600,
    tier: DeviceRamTier.tier1MidRange,
    licenseType: ModelLicenseType.mit,
    url: 'https://huggingface.co/deepseek-ai/DeepSeek-R1-Distill-Qwen-1.5B/resolve/main/model.bin',
  ),
  LocalModelDescriptor(
    id: 'phi-4-mini',
    displayName: 'Phi-4 Mini',
    modelType: ModelType.llama,
    sizeLabel: '3.9GB',
    minRamMb: 6144,
    estimatedFootprintMb: 3200,
    requiredDiskMb: 6000,
    tier: DeviceRamTier.tier1MidRange,
    licenseType: ModelLicenseType.mit,
    url: 'https://huggingface.co/microsoft/phi-4-mini/resolve/main/model.bin',
  ),
  LocalModelDescriptor(
    id: 'smolLM-135m',
    displayName: 'SmolLM 135M',
    modelType: ModelType.gemmaIt,
    sizeLabel: '135MB',
    minRamMb: 1024,
    estimatedFootprintMb: 256,
    requiredDiskMb: 256,
    tier: DeviceRamTier.tier1MidRange,
    licenseType: ModelLicenseType.apache2,
    url: 'https://huggingface.co/HuggingFaceTB/SmolLM-135M-Instruct/resolve/main/model.bin',
  ),
  LocalModelDescriptor(
    id: 'gemma-4-e2b',
    displayName: 'Gemma 4 E2B',
    modelType: ModelType.gemmaIt,
    sizeLabel: '2.58GB',
    minRamMb: 6144,
    estimatedFootprintMb: 1536,
    requiredDiskMb: 3900,
    tier: DeviceRamTier.tier1MidRange,
    licenseType: ModelLicenseType.apache2,
    url: 'https://huggingface.co/google/gemma-4-2b-it/resolve/main/model.bin',
  ),
  LocalModelDescriptor(
    id: 'medgemma-1.5-4b',
    displayName: 'MedGemma 1.5 4B',
    modelType: ModelType.gemmaIt,
    sizeLabel: '2.8GB',
    minRamMb: 8192,
    estimatedFootprintMb: 2800,
    requiredDiskMb: 4500,
    tier: DeviceRamTier.tier1MidRange,
    licenseType: ModelLicenseType.haiDef,
    termsUrl: kHaiDefTermsUrl,
    url: 'https://huggingface.co/google/medgemma-1.5-4b-it',
  ),
  LocalModelDescriptor(
    id: 'medgemma-2-e4b',
    displayName: 'MedGemma 2 E4B',
    modelType: ModelType.gemmaIt,
    sizeLabel: '4.69GB',
    minRamMb: 12288,
    estimatedFootprintMb: 4800,
    requiredDiskMb: 7200,
    tier: DeviceRamTier.tier2Flagship,
    licenseType: ModelLicenseType.haiDef,
    termsUrl: kHaiDefTermsUrl,
    url: 'https://huggingface.co/litert-community/medgemma-2-e4b-it-litert-lm',
  ),
];
