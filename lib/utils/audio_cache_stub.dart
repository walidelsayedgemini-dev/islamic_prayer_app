class AudioDownloadProgress {
  final int receivedBytes;
  final int? totalBytes;

  const AudioDownloadProgress({
    required this.receivedBytes,
    required this.totalBytes,
  });

  double? get ratio {
    final total = totalBytes;
    if (total == null || total <= 0) return null;
    return (receivedBytes / total).clamp(0.0, 1.0);
  }
}

class AudioCacheHelper {
  static bool get supportsOfflineFileCache => false;

  static Future<String?> getExistingFilePath(String trackKey) async => null;

  static Future<Set<String>> listCachedTrackKeys() async => <String>{};

  static Future<int?> getCachedTrackBytes(String trackKey) async => null;

  static Future<String?> downloadTrack(
    String trackKey,
    String url, {
    void Function(AudioDownloadProgress progress)? onProgress,
  }) async {
    return null;
  }

  static Future<void> deleteCachedTrack(String trackKey) async {}

  static Future<int> getCacheSizeBytes() async => 0;

  static Future<void> clearAllCache() async {}
}
