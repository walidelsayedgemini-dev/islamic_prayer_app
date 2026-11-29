import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'offline_content_storage_contract.dart';

OfflineContentStorage createOfflineContentStorage() =>
    FileOfflineContentStorage();

class FileOfflineContentStorage implements OfflineContentStorage {
  FileOfflineContentStorage({Directory? rootDirectory})
      : _providedRootDirectory = rootDirectory;

  final Directory? _providedRootDirectory;
  Future<Directory>? _directoryFuture;

  @override
  bool get usesSharedPreferences => false;

  Future<Directory> get _directory => _directoryFuture ??= _resolveDirectory();

  Future<Directory> _resolveDirectory() async {
    final base =
        _providedRootDirectory ?? await getApplicationSupportDirectory();
    final directory = _providedRootDirectory == null
        ? Directory('${base.path}${Platform.pathSeparator}offline_content')
        : base;
    await directory.create(recursive: true);
    return directory;
  }

  @override
  Future<Map<String, OfflineContentRecord>> loadManifest() async {
    final file = File(
        '${(await _directory).path}${Platform.pathSeparator}manifest.json');
    if (!await file.exists()) return {};
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map ||
          decoded['version'] != 2 ||
          decoded['entries'] is! Map) {
        return {};
      }
      final entries = <String, OfflineContentRecord>{};
      for (final entry in (decoded['entries'] as Map).entries) {
        final id = entry.key.toString();
        final record = OfflineContentRecord.fromJson(entry.value);
        if (_validId(id) && record != null) entries[id] = record;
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
    final encodedId = base64Url.encode(utf8.encode(id)).replaceAll('=', '');
    final fileName = 'v2_${encodedId}_$sha256.json';
    final directory = await _directory;
    final destination =
        File('${directory.path}${Platform.pathSeparator}$fileName');

    if (await destination.exists()) {
      try {
        if (await destination.readAsString() == serializedJson) return fileName;
      } catch (_) {}
      await destination.delete();
    }

    final temporary = File('${destination.path}.part');
    if (await temporary.exists()) await temporary.delete();
    await temporary.writeAsString(serializedJson, encoding: utf8, flush: true);
    if (await temporary.length() != utf8.encode(serializedJson).length) {
      await temporary.delete();
      throw const FileSystemException('Offline content write size mismatch.');
    }
    await temporary.rename(destination.path);
    return fileName;
  }

  @override
  Future<String?> readPayload(String fileName) async {
    if (!_validFileName(fileName)) return null;
    final file =
        File('${(await _directory).path}${Platform.pathSeparator}$fileName');
    if (!await file.exists()) return null;
    try {
      return await file.readAsString(encoding: utf8);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeManifest(Map<String, OfflineContentRecord> entries) async {
    final directory = await _directory;
    final manifest =
        File('${directory.path}${Platform.pathSeparator}manifest.json');
    final temporary = File('${manifest.path}.part');
    if (await temporary.exists()) await temporary.delete();
    final payload = jsonEncode({
      'version': 2,
      'entries': {
        for (final entry in entries.entries) entry.key: entry.value.toJson(),
      },
    });
    await temporary.writeAsString(payload, encoding: utf8, flush: true);
    await temporary.rename(manifest.path);
  }

  @override
  Future<void> deletePayload(String fileName) async {
    if (!_validFileName(fileName)) return;
    final file =
        File('${(await _directory).path}${Platform.pathSeparator}$fileName');
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> cleanupExcept(Set<String> keepFileNames) async {
    final directory = await _directory;
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (name == 'manifest.json') continue;
      if (name.endsWith('.part') ||
          (name.endsWith('.json') && !keepFileNames.contains(name))) {
        await entity.delete();
      }
    }
  }
}

bool _validId(String id) =>
    id.isNotEmpty &&
    id.length <= 160 &&
    !RegExp(r'[\\/\x00-\x1f]').hasMatch(id);

bool _validFileName(String name) =>
    name.startsWith('v2_') &&
    name.endsWith('.json') &&
    !name.contains('/') &&
    !name.contains('\\') &&
    !name.contains('..');
