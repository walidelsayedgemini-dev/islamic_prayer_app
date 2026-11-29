import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'offline_content_storage_contract.dart';

const String _manifestKey = 'firdaws_offline_downloads_index_v1';
const String _legacyPayloadPrefix = 'firdaws_offline_payload_v1_';
const String _versionedPayloadPrefix = 'firdaws_offline_payload_v2_';

OfflineContentStorage createOfflineContentStorage() =>
    SharedPreferencesOfflineContentStorage();

class SharedPreferencesOfflineContentStorage implements OfflineContentStorage {
  @override
  bool get usesSharedPreferences => true;

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  @override
  Future<Map<String, OfflineContentRecord>> loadManifest() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_manifestKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      if (decoded['version'] == 2 && decoded['entries'] is Map) {
        final entries = <String, OfflineContentRecord>{};
        for (final entry in (decoded['entries'] as Map).entries) {
          final id = entry.key.toString();
          final record = OfflineContentRecord.fromJson(entry.value);
          if (_validId(id) && record != null) entries[id] = record;
        }
        return entries;
      }
      // Backward-compatible v1 index: {id: byteLength}.
      final entries = <String, OfflineContentRecord>{};
      for (final entry in decoded.entries) {
        final id = entry.key.toString();
        final size = entry.value;
        if (_validId(id) && size is num && size >= 0) {
          entries[id] = OfflineContentRecord(
            fileName: 'legacy:$id',
            byteLength: size.toInt(),
            sha256: '',
          );
        }
      }
      return entries;
    } catch (_) {
      return {};
    }
  }

  @override
  Future<String> writePayload({
    required String id,
    required String serializedJson,
    required String sha256,
  }) async {
    if (!_validId(id) || !RegExp(r'^[a-f0-9]{64}$').hasMatch(sha256)) {
      throw const FormatException('Invalid offline content key or digest.');
    }
    final fileName =
        'v2_${base64Url.encode(utf8.encode(id)).replaceAll('=', '')}_$sha256';
    final saved = await (await _prefs).setString(
      '$_versionedPayloadPrefix$fileName',
      serializedJson,
    );
    if (!saved) throw StateError('Could not persist offline content.');
    return fileName;
  }

  @override
  Future<String?> readPayload(String fileName) async {
    final prefs = await _prefs;
    if (fileName.startsWith('legacy:')) {
      return prefs.getString('$_legacyPayloadPrefix${fileName.substring(7)}');
    }
    return prefs.getString('$_versionedPayloadPrefix$fileName');
  }

  @override
  Future<void> writeManifest(Map<String, OfflineContentRecord> entries) async {
    final payload = jsonEncode({
      'version': 2,
      'entries': {
        for (final entry in entries.entries) entry.key: entry.value.toJson(),
      },
    });
    final saved = await (await _prefs).setString(_manifestKey, payload);
    if (!saved) throw StateError('Could not persist offline content index.');
  }

  @override
  Future<void> deletePayload(String fileName) async {
    final prefs = await _prefs;
    if (fileName.startsWith('legacy:')) {
      await prefs.remove('$_legacyPayloadPrefix${fileName.substring(7)}');
    } else {
      await prefs.remove('$_versionedPayloadPrefix$fileName');
    }
  }

  @override
  Future<void> cleanupExcept(Set<String> keepFileNames) async {
    final prefs = await _prefs;
    final staleKeys = prefs
        .getKeys()
        .where((key) => key.startsWith(_versionedPayloadPrefix))
        .where((key) => !keepFileNames
            .contains(key.substring(_versionedPayloadPrefix.length)))
        .toList(growable: false);
    for (final key in staleKeys) {
      await prefs.remove(key);
    }
  }
}

bool _validId(String id) =>
    id.isNotEmpty &&
    id.length <= 160 &&
    !RegExp(r'[\\/\x00-\x1f]').hasMatch(id);
