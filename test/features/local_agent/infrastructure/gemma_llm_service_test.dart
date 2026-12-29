import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/hai_def_consent_gate.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/vector_store_service.dart';
import 'package:orionhealth_health/features/local_agent/domain/services/llm_adapter.dart';
import 'package:orionhealth_health/features/settings/domain/services/device_capability_service.dart';
import 'package:orionhealth_health/features/user_profile/domain/repositories/user_profile_repository.dart';
import 'package:orionhealth_health/features/user_profile/domain/entities/user_profile.dart';
import 'package:orionhealth_health/features/local_agent/infrastructure/gemma_llm_service.dart';
import 'package:orionhealth_health/features/local_agent/infrastructure/llm_service.dart';

class MockVectorStoreService extends Mock implements VectorStoreService {}
class MockUserProfileRepository extends Mock implements UserProfileRepository {}
class MockLlmAdapter extends Mock implements LlmAdapter {}
class MockDeviceCapabilityService extends Mock implements DeviceCapabilityService {}

DeviceCapability _fakeCapability(int totalMemoryMb) => DeviceCapability(
      tier: totalMemoryMb >= 8192
          ? DeviceCapabilityTier.high
          : DeviceCapabilityTier.medium,
      totalMemoryMb: totalMemoryMb,
      availableMemoryMb: (totalMemoryMb * 0.4).round(),
      processorCount: 8,
      supportsGeminiCloud: false,
      recommendedModel: 'gemma-4-e2b',
      hasGpu: true,
      os: 'android',
    );

void main() {
  late MockVectorStoreService mockVectorStore;
  late MockUserProfileRepository mockUserProfileRepo;
  late MockLlmAdapter mockAdapter;
  late GemmaLlmService service;

  setUpAll(() {
    registerFallbackValue('test-query');
  });

  setUp(() {
    mockVectorStore = MockVectorStoreService();
    mockUserProfileRepo = MockUserProfileRepository();
    mockAdapter = MockLlmAdapter();

    service = GemmaLlmService(
      mockVectorStore,
      mockUserProfileRepo,
      mockAdapter,
    );
  });

  group('GemmaLlmService', () {
    test('implements LlmService interface', () {
      expect(service, isA<LlmService>());
    });

    test('generate streams full response when adapter is available', () async {
      when(() => mockUserProfileRepo.getUserProfile())
          .thenAnswer((_) async => null);
      when(() => mockVectorStore.search(any()))
          .thenAnswer((_) async => ['Diabetes ICD-10: E11']);
      when(() => mockAdapter.isAvailable()).thenAnswer((_) async => true);
      when(() => mockAdapter.generate(any())).thenAnswer(
        (_) async => 'Respuesta completa de Gemma',
      );

      final result = StringBuffer();
      await service.generate('¿Qué es diabetes?').forEach(result.write);

      expect(result.toString(), contains('Respuesta completa de Gemma'));
    });

    test('generate uses offline fallback when adapter is not available', () async {
      when(() => mockUserProfileRepo.getUserProfile())
          .thenAnswer((_) async => null);
      when(() => mockVectorStore.search(any()))
          .thenAnswer((_) async => ['Diabetes ICD-10: E11']);
      when(() => mockAdapter.isAvailable()).thenAnswer((_) async => false);

      final result = StringBuffer();
      await service.generate('diabetes').forEach(result.write);

      final response = result.toString();
      expect(response, contains('OrionHealth (modo offline)'));
      expect(response, contains('Diabetes ICD-10: E11'));
    });

    test('generate uses offline fallback when adapter throws', () async {
      when(() => mockUserProfileRepo.getUserProfile())
          .thenAnswer((_) async => null);
      when(() => mockVectorStore.search(any()))
          .thenAnswer((_) async => ['Blood pressure']);
      when(() => mockAdapter.isAvailable()).thenAnswer((_) async => true);
      when(() => mockAdapter.generate(any())).thenThrow(
        Exception('Adapter error'),
      );

      final result = StringBuffer();
      await service.generate('blood pressure').forEach(result.write);

      final response = result.toString();
      expect(response, contains('OrionHealth (modo offline)'));
      expect(response, contains('Blood pressure'));
    });

    test('generate offline fallback shows no-context message when no docs', () async {
      when(() => mockUserProfileRepo.getUserProfile())
          .thenAnswer((_) async => null);
      when(() => mockVectorStore.search(any()))
          .thenAnswer((_) async => []);
      when(() => mockAdapter.isAvailable()).thenAnswer((_) async => false);

      final result = StringBuffer();
      await service.generate('unknown query').forEach(result.write);

      final response = result.toString();
      expect(response, contains('No tengo información médica local relevante'));
    });

    test('never falls back to cloud even when allowCloudApi is true (ADR-ORION-002)', () async {
      when(() => mockUserProfileRepo.getUserProfile())
          .thenAnswer((_) async => UserProfile(allowCloudApi: true));
      when(() => mockVectorStore.search(any()))
          .thenAnswer((_) async => []);
      when(() => mockAdapter.isAvailable()).thenAnswer((_) async => false);

      final result = StringBuffer();
      await service.generate('test').forEach(result.write);

      final response = result.toString();
      expect(response, contains('OrionHealth (modo offline)'));
    });

    test('short-circuits on urgent red flag without invoking LLM adapter', () async {
      final result = StringBuffer();
      await service
          .generate('Tengo dolor de pecho y no puedo respirar')
          .forEach(result.write);

      expect(result.toString(), contains('bandera roja'));
      verifyNever(() => mockAdapter.isAvailable());
      verifyNever(() => mockAdapter.generate(any()));
    });

    test('falls back to offline output when LLM hallucinates ungrounded numeric claim', () async {
      when(() => mockUserProfileRepo.getUserProfile())
          .thenAnswer((_) async => null);
      when(() => mockVectorStore.search(any()))
          .thenAnswer((_) async => ['Glucosa registrada: 95 mg/dL']);
      when(() => mockAdapter.isAvailable()).thenAnswer((_) async => true);
      when(() => mockAdapter.generate(any())).thenAnswer(
        (_) async => 'Toma 500 mg cada 6 horas.',
      );

      final result = StringBuffer();
      await service.generate('¿Cómo está mi glucosa?').forEach(result.write);

      final response = result.toString();
      expect(response, contains('OrionHealth (modo offline)'));
      expect(response, contains('Glucosa registrada: 95 mg/dL'));
      expect(response, isNot(contains('500 mg')));
    });
  });

  group('GemmaLlmService ADR-ORION-003 gates', () {
    test('fails closed to offline fallback when MedGemma 2 E4B lacks HAI-DEF consent', () async {
      final consentGate = InMemoryHaiDefConsentGate();
      final mockCap = MockDeviceCapabilityService();
      final gatedService = GemmaLlmService(
        mockVectorStore,
        mockUserProfileRepo,
        mockAdapter,
        haiDefConsentGate: consentGate,
        deviceCapabilityService: mockCap,
      );

      when(() => mockUserProfileRepo.getUserProfile())
          .thenAnswer((_) async => null);
      when(() => mockVectorStore.search(any()))
          .thenAnswer((_) async => ['HbA1c registrada: 5.8 %']);
      when(() => mockAdapter.isAvailable()).thenAnswer((_) async => true);
      when(() => mockAdapter.modelName).thenReturn('medgemma-2-e4b');

      final result = StringBuffer();
      await gatedService.generate('Resume mi HbA1c').forEach(result.write);

      expect(result.toString(), contains('OrionHealth (modo offline)'));
      verifyNever(() => mockAdapter.generate(any()));
    });

    test('fails closed to offline fallback when device RAM is below MedGemma 2 E4B floor', () async {
      final consentGate = InMemoryHaiDefConsentGate();
      await consentGate.recordAcceptance(modelId: 'medgemma-2-e4b');
      final mockCap = MockDeviceCapabilityService();
      final gatedService = GemmaLlmService(
        mockVectorStore,
        mockUserProfileRepo,
        mockAdapter,
        haiDefConsentGate: consentGate,
        deviceCapabilityService: mockCap,
      );

      when(() => mockUserProfileRepo.getUserProfile())
          .thenAnswer((_) async => null);
      when(() => mockVectorStore.search(any()))
          .thenAnswer((_) async => ['HbA1c registrada: 5.8 %']);
      when(() => mockAdapter.isAvailable()).thenAnswer((_) async => true);
      when(() => mockAdapter.modelName).thenReturn('medgemma-2-e4b');
      when(() => mockCap.detectCapability())
          .thenAnswer((_) async => _fakeCapability(8192));

      final result = StringBuffer();
      await gatedService.generate('Resume mi HbA1c').forEach(result.write);

      expect(result.toString(), contains('OrionHealth (modo offline)'));
      verifyNever(() => mockAdapter.generate(any()));
    });

    test('runs MedGemma 2 E4B when HAI-DEF consent is accepted and RAM >= 12 GB', () async {
      final consentGate = InMemoryHaiDefConsentGate();
      await consentGate.recordAcceptance(modelId: 'medgemma-2-e4b');
      final mockCap = MockDeviceCapabilityService();
      final gatedService = GemmaLlmService(
        mockVectorStore,
        mockUserProfileRepo,
        mockAdapter,
        haiDefConsentGate: consentGate,
        deviceCapabilityService: mockCap,
      );

      when(() => mockUserProfileRepo.getUserProfile())
          .thenAnswer((_) async => null);
      when(() => mockVectorStore.search(any()))
          .thenAnswer((_) async => ['HbA1c registrada: 5.8 %']);
      when(() => mockAdapter.isAvailable()).thenAnswer((_) async => true);
      when(() => mockAdapter.modelName).thenReturn('medgemma-2-e4b');
      when(() => mockCap.detectCapability())
          .thenAnswer((_) async => _fakeCapability(12288));
      when(() => mockAdapter.generate(any())).thenAnswer(
        (_) async => 'Tu registro muestra HbA1c de 5.8 %. Pregunta a tu médico sobre el seguimiento.',
      );

      final result = StringBuffer();
      await gatedService.generate('Resume mi HbA1c').forEach(result.write);

      expect(result.toString(), contains('HbA1c de 5.8 %'));
      verify(() => mockAdapter.generate(any())).called(1);
    });
  });
}
