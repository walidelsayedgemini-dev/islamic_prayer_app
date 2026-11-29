class OfflineContentRecord {
  const OfflineContentRecord({
    required this.fileName,
    required this.byteLength,
    required this.sha256,
  });

  final String fileName;
  final int byteLength;
  final String sha256;

  Map<String, Object?> toJson() => {
        'fileName': fileName,
        'byteLength': byteLength,
        'sha256': sha256,
      };

  static OfflineContentRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final fileName = raw['fileName'];
    final byteLength = raw['byteLength'];
    final sha256 = raw['sha256'];
    if (fileName is! String ||
        fileName.isEmpty ||
        fileName.contains('/') ||
        fileName.contains('\\') ||
        fileName == '.' ||
        fileName == '..' ||
        byteLength is! num ||
        byteLength < 0 ||
        sha256 is! String ||
        (sha256.isNotEmpty && !RegExp(r'^[a-f0-9]{64}$').hasMatch(sha256))) {
      return null;
    }
    return OfflineContentRecord(
      fileName: fileName,
      byteLength: byteLength.toInt(),
      sha256: sha256,
    );
  }
}

abstract interface class OfflineContentStorage {
  /// True for browser storage, where the existing SharedPreferences layout is
  /// still the platform's durable backend.
  bool get usesSharedPreferences;

  Future<Map<String, OfflineContentRecord>> loadManifest();

  /// Writes payload bytes under a versioned, content-addressed name and returns
  /// the safe storage key to place in the manifest.
  Future<String> writePayload({
    required String id,
    required String serializedJson,
    required String sha256,
  });

  Future<String?> readPayload(String fileName);
  Future<void> writeManifest(Map<String, OfflineContentRecord> entries);
  Future<void> deletePayload(String fileName);
  Future<void> cleanupExcept(Set<String> keepFileNames);
}
