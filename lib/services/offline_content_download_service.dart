import 'dart:async';
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'offline_content_storage.dart';

/// Service for optional offline copies of books and stories.
/// Native payloads live in app-support files; Web retains browser preferences.
class OfflineContentDownloadService extends ChangeNotifier {
  OfflineContentDownloadService._({
    OfflineContentStorage? storage,
    Future<SharedPreferences> Function()? preferencesProvider,
    int maxBytes = maxDownloadedBytes,
  })  : _storage = storage ?? createOfflineContentStorage(),
        _preferencesProvider =
            preferencesProvider ?? SharedPreferences.getInstance,
        _maxBytes = maxBytes;

  static final OfflineContentDownloadService instance =
      OfflineContentDownloadService._();

  @visibleForTesting
  static OfflineContentDownloadService forTesting({
    required OfflineContentStorage storage,
    required Future<SharedPreferences> Function() preferencesProvider,
    int maxBytes = maxDownloadedBytes,
  }) =>
      OfflineContentDownloadService._(
        storage: storage,
        preferencesProvider: preferencesProvider,
        maxBytes: maxBytes,
      );

  static const String _prefsIndexKey = 'firdaws_offline_downloads_index_v1';
  static const String _prefsPayloadPrefix = 'firdaws_offline_payload_v1_';
  static const int maxDownloadedBytes = 100 * 1024 * 1024;

  static final Sha256 _sha256 = Sha256();
  final OfflineContentStorage _storage;
  final Future<SharedPreferences> Function() _preferencesProvider;
  final int _maxBytes;
  final Map<String, OfflineContentRecord> _entries = {};
  final Set<String> _downloadingIds = {};

  Future<void>? _initializing;
  Future<void> _mutationQueue = Future<void>.value();
  bool _initialized = false;

  bool get isInitialized => _initialized;
  Set<String> get downloadedIds => Set.unmodifiable(_entries.keys);
  int get totalDownloadedCount => _entries.length;
  int get totalDownloadedBytes =>
      _entries.values.fold<int>(0, (sum, entry) => sum + entry.byteLength);

  bool isDownloaded(String id) => _entries.containsKey(id);
  bool isDownloading(String id) => _downloadingIds.contains(id);
  int downloadedSizeBytes(String id) => _entries[id]?.byteLength ?? 0;

  Future<void> init() {
    if (_initialized) return Future<void>.value();
    return _initializing ??= _initialize();
  }

  Future<void> _initialize() async {
    try {
      final prefs = await _preferencesProvider();
      var entries = await _storage.loadManifest();
      var manifestChanged = false;
      final migratedLegacyIds = <String>{};
      final legacyFilesToDelete = <String>{};

      // Native migration from the previous SharedPreferences payload store.
      if (!_storage.usesSharedPreferences) {
        final legacyIndex = _parseLegacyIndex(prefs.getString(_prefsIndexKey));
        for (final id in legacyIndex.keys) {
          if (!_validId(id) || entries.containsKey(id)) continue;
          final raw = prefs.getString('$_prefsPayloadPrefix$id');
          if (raw == null) continue;
          try {
            entries[id] = await _storeSerialized(id, raw);
            migratedLegacyIds.add(id);
            manifestChanged = true;
          } catch (error) {
            debugPrint('Offline content migration failed ($id): $error');
          }
        }
      }

      // Upgrade browser v1 entries and any interrupted legacy records to a
      // checksum-bearing, versioned record before deleting the old payload.
      for (final item in List<MapEntry<String, OfflineContentRecord>>.of(
        entries.entries,
      )) {
        final id = item.key;
        final record = item.value;
        if (record.sha256.isNotEmpty) continue;
        final raw = await _storage.readPayload(record.fileName);
        if (raw == null) {
          entries.remove(id);
          manifestChanged = true;
          continue;
        }
        try {
          final upgraded = await _storeSerialized(id, raw);
          entries[id] = upgraded;
          legacyFilesToDelete.add(record.fileName);
          manifestChanged = true;
        } catch (error) {
          debugPrint('Offline content index upgrade failed ($id): $error');
        }
      }

      // Do not advertise missing or corrupt payloads as downloaded.
      for (final item in List<MapEntry<String, OfflineContentRecord>>.of(
        entries.entries,
      )) {
        final raw = await _storage.readPayload(item.value.fileName);
        if (raw == null || !await _verifyRecord(raw, item.value)) {
          entries.remove(item.key);
          manifestChanged = true;
        }
      }

      if (manifestChanged) {
        await _storage.writeManifest(entries);
      }

      // Delete legacy sources only after the versioned manifest is durable.
      for (final id in migratedLegacyIds) {
        await prefs.remove('$_prefsPayloadPrefix$id');
      }
      if (migratedLegacyIds.isNotEmpty) {
        final legacyIndex = _parseLegacyIndex(prefs.getString(_prefsIndexKey));
        for (final id in migratedLegacyIds) {
          legacyIndex.remove(id);
        }
        if (legacyIndex.isEmpty) {
          await prefs.remove(_prefsIndexKey);
        } else {
          await prefs.setString(_prefsIndexKey, jsonEncode(legacyIndex));
        }
      }
      for (final fileName in legacyFilesToDelete) {
        await _storage.deletePayload(fileName);
      }
      await _storage.cleanupExcept(
        entries.values.map((entry) => entry.fileName).toSet(),
      );
      _entries
        ..clear()
        ..addAll(entries);
    } catch (error) {
      debugPrint('OfflineContentDownloadService init: $error');
    } finally {
      _initialized = true;
      _initializing = null;
      notifyListeners();
    }
  }

  /// Saves a validated bundle. The optional source check is informational only;
  /// bundled content remains usable if the source endpoint is unavailable.
  Future<bool> downloadContent({
    required String id,
    required Map<String, dynamic> offlineBundleJson,
    String? remoteVerificationUrl,
  }) async {
    await init();
    if (!_validId(id) || _downloadingIds.contains(id)) return false;

    _downloadingIds.add(id);
    notifyListeners();

    try {
      final enrichedBundle = Map<String, dynamic>.from(offlineBundleJson);
      enrichedBundle['downloadedAt'] = DateTime.now().toIso8601String();
      enrichedBundle['offlineReady'] = true;

      if (remoteVerificationUrl != null && remoteVerificationUrl.isNotEmpty) {
        try {
          final uri = Uri.parse(remoteVerificationUrl);
          if (uri.scheme == 'https') {
            final response =
                await http.get(uri).timeout(const Duration(seconds: 4));
            enrichedBundle['remoteVerified'] =
                response.statusCode >= 200 && response.statusCode < 300;
          } else {
            enrichedBundle['remoteVerified'] = false;
          }
        } catch (_) {
          enrichedBundle['remoteVerified'] = false;
        }
      }

      final serialized = jsonEncode(enrichedBundle);
      final byteLength = utf8.encode(serialized).length;
      return await _withMutationQueue(() async {
        final previous = _entries[id];
        final projectedSize =
            totalDownloadedBytes - (previous?.byteLength ?? 0) + byteLength;
        if (projectedSize > _maxBytes) return false;

        final nextRecord = await _storeSerialized(id, serialized);
        final nextEntries = Map<String, OfflineContentRecord>.from(_entries)
          ..[id] = nextRecord;
        try {
          await _storage.writeManifest(nextEntries);
        } catch (_) {
          if (previous?.fileName != nextRecord.fileName) {
            await _storage.deletePayload(nextRecord.fileName);
          }
          rethrow;
        }

        _entries
          ..clear()
          ..addAll(nextEntries);
        if (previous != null && previous.fileName != nextRecord.fileName) {
          await _storage.deletePayload(previous.fileName);
        }
        await _storage.cleanupExcept(
          _entries.values.map((entry) => entry.fileName).toSet(),
        );
        return true;
      });
    } catch (error) {
      debugPrint('OfflineContentDownloadService download error ($id): $error');
      return false;
    } finally {
      _downloadingIds.remove(id);
      notifyListeners();
    }
  }

  Future<Map<String, dynamic>?> readOfflineBundle(String id) async {
    await init();
    final record = _entries[id];
    if (record == null) return null;
    try {
      final raw = await _storage.readPayload(record.fileName);
      if (raw == null || !await _verifyRecord(raw, record)) {
        await _removeCorruptEntry(id, record);
        return null;
      }
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      await _removeCorruptEntry(id, record);
      return null;
    }
  }

  Future<void> _removeCorruptEntry(
    String id,
    OfflineContentRecord record,
  ) async {
    await _withMutationQueue(() async {
      if (_entries[id] != record) return;
      final nextEntries = Map<String, OfflineContentRecord>.from(_entries)
        ..remove(id);
      try {
        await _storage.writeManifest(nextEntries);
      } catch (error) {
        debugPrint('Offline content cleanup index failed ($id): $error');
        return;
      }
      _entries
        ..clear()
        ..addAll(nextEntries);
      await _storage.deletePayload(record.fileName);
      await _storage.cleanupExcept(
        _entries.values.map((entry) => entry.fileName).toSet(),
      );
      notifyListeners();
    });
  }

  Future<void> removeDownload(String id) async {
    await init();
    await _withMutationQueue(() async {
      final previous = _entries[id];
      if (previous == null) return;
      final nextEntries = Map<String, OfflineContentRecord>.from(_entries)
        ..remove(id);
      try {
        await _storage.writeManifest(nextEntries);
      } catch (error) {
        debugPrint('OfflineContentDownloadService remove index error: $error');
        return;
      }
      _entries
        ..clear()
        ..addAll(nextEntries);
      await _storage.deletePayload(previous.fileName);
      await _storage.cleanupExcept(
        _entries.values.map((entry) => entry.fileName).toSet(),
      );
      notifyListeners();
    });
  }

  Future<OfflineContentRecord> _storeSerialized(
    String id,
    String serialized,
  ) async {
    final bytes = utf8.encode(serialized);
    final digest = await _digest(bytes);
    final fileName = await _storage.writePayload(
      id: id,
      serializedJson: serialized,
      sha256: digest,
    );
    return OfflineContentRecord(
      fileName: fileName,
      byteLength: bytes.length,
      sha256: digest,
    );
  }

  Future<String> _digest(List<int> bytes) async {
    final digest = await _sha256.hash(bytes);
    return digest.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  bool _matchesRecord(String serialized, OfflineContentRecord record) {
    if (record.sha256.isEmpty ||
        utf8.encode(serialized).length != record.byteLength) {
      return false;
    }
    return true;
  }

  Future<bool> _verifyRecord(
    String serialized,
    OfflineContentRecord record,
  ) async {
    if (!_matchesRecord(serialized, record)) return false;
    return await _digest(utf8.encode(serialized)) == record.sha256;
  }

  Map<String, int> _parseLegacyIndex(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['version'] == 2) return {};
      return {
        for (final entry in decoded.entries)
          if (_validId(entry.key.toString()) && entry.value is num)
            entry.key.toString(): (entry.value as num).toInt(),
      };
    } catch (_) {
      return {};
    }
  }

  bool _validId(String id) =>
      id.isNotEmpty &&
      id.length <= 160 &&
      !RegExp(r'[\\/\x00-\x1f]').hasMatch(id);

  Future<T> _withMutationQueue<T>(Future<T> Function() operation) {
    final completer = Completer<T>();
    final next = _mutationQueue.then((_) async {
      try {
        completer.complete(await operation());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    _mutationQueue = next.catchError((Object _) {});
    return completer.future;
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '٠ ك.ب';
    if (bytes < 1024) return '$bytes بايت';
    final kb = (bytes / 1024).toStringAsFixed(1);
    return '$kb ك.ب';
  }
}
