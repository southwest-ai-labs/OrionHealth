import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Current HAI-DEF Terms of Use version identifier tracked locally (non-PHI).
const String kCurrentHaiDefTermsVersion = 'haidef-2026-12';

/// Immutable non-PHI record of a user's explicit HAI-DEF terms acceptance.
class HaiDefConsentRecord {
  final bool accepted;
  final String termsVersion;
  final DateTime acceptedAtUtc;
  final List<String> modelIds;

  const HaiDefConsentRecord({
    required this.accepted,
    required this.termsVersion,
    required this.acceptedAtUtc,
    required this.modelIds,
  });

  Map<String, dynamic> toJson() => {
        'accepted': accepted,
        'termsVersion': termsVersion,
        'acceptedAtUtc': acceptedAtUtc.toIso8601String(),
        'modelIds': modelIds,
      };

  factory HaiDefConsentRecord.fromJson(Map<String, dynamic> json) {
    final rawIds = json['modelIds'];
    final ids = rawIds is List
        ? rawIds.whereType<String>().toList(growable: false)
        : const <String>[];
    return HaiDefConsentRecord(
      accepted: json['accepted'] == true,
      termsVersion: (json['termsVersion'] as String?) ?? '',
      acceptedAtUtc:
          DateTime.tryParse((json['acceptedAtUtc'] as String?) ?? '') ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      modelIds: ids,
    );
  }
}

/// Fail-closed compliance gate for models governed by Google HAI-DEF Terms
/// (e.g. MedGemma 2 E4B, MedGemma 1.5 4B) per ADR-ORION-003.
abstract class HaiDefConsentGate {
  /// Returns `true` only if the user has explicitly accepted [termsVersion]
  /// (and, if [modelId] is specified, that model is covered by the consent).
  Future<bool> isAccepted({
    String? modelId,
    String termsVersion = kCurrentHaiDefTermsVersion,
  });

  /// Persist explicit user acceptance for [modelId] under [termsVersion].
  Future<void> recordAcceptance({
    required String modelId,
    String termsVersion = kCurrentHaiDefTermsVersion,
  });

  /// Clear stored HAI-DEF consent (forces re-acceptance before next run/download).
  Future<void> revokeAll();

  /// Read the current stored consent record, if any.
  Future<HaiDefConsentRecord?> getRecord();
}

/// In-memory [HaiDefConsentGate] implementation for deterministic unit tests.
class InMemoryHaiDefConsentGate implements HaiDefConsentGate {
  HaiDefConsentRecord? _record;

  @override
  Future<bool> isAccepted({
    String? modelId,
    String termsVersion = kCurrentHaiDefTermsVersion,
  }) async {
    final record = _record;
    if (record == null || !record.accepted) return false;
    if (record.termsVersion != termsVersion) return false;
    if (modelId != null && !record.modelIds.contains(modelId)) return false;
    return true;
  }

  @override
  Future<void> recordAcceptance({
    required String modelId,
    String termsVersion = kCurrentHaiDefTermsVersion,
  }) async {
    final existingIds = _record?.termsVersion == termsVersion
        ? Set<String>.from(_record!.modelIds)
        : <String>{};
    existingIds.add(modelId);
    _record = HaiDefConsentRecord(
      accepted: true,
      termsVersion: termsVersion,
      acceptedAtUtc: DateTime.now().toUtc(),
      modelIds: existingIds.toList(growable: false),
    );
  }

  @override
  Future<void> revokeAll() async {
    _record = null;
  }

  @override
  Future<HaiDefConsentRecord?> getRecord() async => _record;
}

/// Local [SharedPreferences]-backed [HaiDefConsentGate] storing strictly
/// non-PHI compliance metadata on device.
class SharedPrefsHaiDefConsentGate implements HaiDefConsentGate {
  static const String _storageKey = 'orion_haidef_consent_v1';
  final Future<SharedPreferences> Function() _prefsProvider;

  SharedPrefsHaiDefConsentGate({
    Future<SharedPreferences> Function()? prefsProvider,
  }) : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  @override
  Future<HaiDefConsentRecord?> getRecord() async {
    try {
      final prefs = await _prefsProvider();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return HaiDefConsentRecord.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> isAccepted({
    String? modelId,
    String termsVersion = kCurrentHaiDefTermsVersion,
  }) async {
    final record = await getRecord();
    if (record == null || !record.accepted) return false;
    if (record.termsVersion != termsVersion) return false;
    if (modelId != null && !record.modelIds.contains(modelId)) return false;
    return true;
  }

  @override
  Future<void> recordAcceptance({
    required String modelId,
    String termsVersion = kCurrentHaiDefTermsVersion,
  }) async {
    final prefs = await _prefsProvider();
    final existing = await getRecord();
    final ids = existing != null && existing.termsVersion == termsVersion
        ? Set<String>.from(existing.modelIds)
        : <String>{};
    ids.add(modelId);

    final updated = HaiDefConsentRecord(
      accepted: true,
      termsVersion: termsVersion,
      acceptedAtUtc: DateTime.now().toUtc(),
      modelIds: ids.toList(growable: false),
    );
    await prefs.setString(_storageKey, jsonEncode(updated.toJson()));
  }

  @override
  Future<void> revokeAll() async {
    final prefs = await _prefsProvider();
    await prefs.remove(_storageKey);
  }
}
