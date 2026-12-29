import 'package:injectable/injectable.dart';
import 'package:isar/isar.dart';
import 'package:medical_standards/medical_standards.dart' as standards;
import '../../../auth/infrastructure/services/encryption_service.dart';
import '../../domain/entities/medication.dart';
import '../../domain/repositories/medication_repository.dart';
import '../services/pharmacy_api_service.dart';

@LazySingleton(as: MedicationRepository)
class IsarMedicationRepository implements MedicationRepository {
  final Isar _isar;
  final PharmacyApiService _apiService;
  final EncryptionService _encryptionService;

  IsarMedicationRepository(
    this._isar,
    this._apiService,
    this._encryptionService,
  );

  Future<String?> _encrypt(String? value) async =>
      value == null ? null : _encryptionService.encryptHealthData(value);

  Future<String?> _decrypt(String? value) async =>
      value == null ? null : _encryptionService.decryptHealthData(value);

  Future<void> _encode(Medication medication) async {
    medication.encryptedName = await _encrypt(medication.name);
    medication.encryptedDosage = await _encrypt(medication.dosage);
    medication.encryptedFrequency = await _encrypt(medication.frequency);
    medication.encryptedNotes = await _encrypt(medication.notes);
    medication.encryptedGenericName = await _encrypt(medication.genericName);
  }

  Future<void> _decode(Medication medication) async {
    // Records saved before encryption was wired have no name to recover.
    medication.name =
        await _decrypt(medication.encryptedName) ?? medication.name;
    medication.dosage = await _decrypt(medication.encryptedDosage);
    medication.frequency = await _decrypt(medication.encryptedFrequency);
    medication.notes = await _decrypt(medication.encryptedNotes);
    medication.genericName = await _decrypt(medication.encryptedGenericName);
  }

  @override
  Future<List<Medication>> getAllMedications() async {
    final medications = await _isar.medications.where().findAll();
    for (final medication in medications) {
      await _decode(medication);
    }
    return medications;
  }

  @override
  Future<void> saveMedication(Medication medication) async {
    await _encode(medication);
    await _isar.writeTxn(() async {
      await _isar.medications.put(medication);
    });
  }

  @override
  Future<void> deleteMedication(int id) async {
    await _isar.writeTxn(() async {
      await _isar.medications.delete(id);
    });
  }

  @override
  Future<List<Medication>> searchMedications(String query) async {
    final Map<String, Medication> mergedResults = {};

    // 1. Search locally in medical_standards catalog
    final localResults = standards.MedicationCatalog.all
        .where((m) =>
            m.displayName.toLowerCase().contains(query.toLowerCase()) ||
            (m.genericName?.toLowerCase().contains(query.toLowerCase()) ?? false))
        .map((m) => Medication(
              name: m.displayName,
              rxNormCode: m.code,
              drugClass: m.drugClass,
              genericName: m.genericName,
              startDate: DateTime.now(),
            ));

    for (var m in localResults) {
      if (m.rxNormCode != null) mergedResults[m.rxNormCode!] = m;
    }

    if (mergedResults.length >= 5) {
      return mergedResults.values.toList();
    }

    // 2. Search in Isar cache (previously searched medications)
    final allCached = await getAllMedications();
    final cachedResults = allCached.where((m) =>
      m.name.toLowerCase().contains(query.toLowerCase()) ||
      (m.genericName?.toLowerCase().contains(query.toLowerCase()) ?? false)
    ).toList();

    for (var m in cachedResults) {
      if (m.rxNormCode != null) mergedResults[m.rxNormCode!] = m;
    }

    // 3. Fallback to API if online or if merged results are few
    if (mergedResults.length < 5) {
      final apiResults = await _apiService.searchMedications(query);
      for (var m in apiResults) {
        if (m.rxNormCode != null && !mergedResults.containsKey(m.rxNormCode)) {
          mergedResults[m.rxNormCode!] = m;
        }
      }
    }

    return mergedResults.values.toList();
  }

  @override
  Future<Medication?> getMedicationDetails(String code) async {
    // 1. Check local catalog
    final localMed = standards.MedicationCatalog.findByCode(code);
    if (localMed != null) {
      return Medication(
        name: localMed.displayName,
        rxNormCode: localMed.code,
        drugClass: localMed.drugClass,
        genericName: localMed.genericName,
        startDate: DateTime.now(),
      );
    }

    // 2. Check Isar cache
    final cachedMed = await _isar.medications.filter().rxNormCodeEqualTo(code).findFirst();
    if (cachedMed != null) {
      await _decode(cachedMed);
      return cachedMed;
    }

    // 3. Fetch from API
    return await _apiService.getMedicationDetails(code);
  }
}
