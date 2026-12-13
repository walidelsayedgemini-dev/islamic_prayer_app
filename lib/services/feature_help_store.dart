import 'package:shared_preferences/shared_preferences.dart';

/// The only surfaces that may show the first-use help affordance.
enum FeatureHelpFeature {
  quranReader,
  tasbih,
  audioDownloads,
}

extension FeatureHelpFeatureLabels on FeatureHelpFeature {
  /// Stable, namespaced suffix used for local persistence.
  String get storageId {
    switch (this) {
      case FeatureHelpFeature.quranReader:
        return 'quran_reader';
      case FeatureHelpFeature.tasbih:
        return 'tasbih';
      case FeatureHelpFeature.audioDownloads:
        return 'audio_downloads';
    }
  }
}

typedef FeatureHelpPreferencesProvider = Future<SharedPreferences> Function();

/// Local, serial feature-help state.
///
/// Each feature owns one boolean. A failed read is treated as unseen so help
/// remains discoverable, while a failed write does not affect the current
/// screen session. There is deliberately no global reset or migration here.
class FeatureHelpStore {
  static const String keyPrefix = 'feature_help_seen_v1_';

  final FeatureHelpPreferencesProvider _preferencesProvider;

  FeatureHelpStore({
    FeatureHelpPreferencesProvider? preferencesProvider,
  }) : _preferencesProvider =
            preferencesProvider ?? SharedPreferences.getInstance;

  /// The exact preference key used for [feature], useful for backup review.
  String keyFor(FeatureHelpFeature feature) => '$keyPrefix${feature.storageId}';

  Future<bool> hasSeen(FeatureHelpFeature feature) async {
    try {
      final preferences = await _preferencesProvider();
      return preferences.getBool(keyFor(feature)) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Persists that the first-use prompt has been dismissed or skipped.
  Future<bool> markSeen(FeatureHelpFeature feature) async {
    try {
      final preferences = await _preferencesProvider();
      return await preferences.setBool(keyFor(feature), true);
    } catch (_) {
      return false;
    }
  }

  /// Test/support hook for an explicit per-feature reset; never used at app init.
  Future<bool> clearSeen(FeatureHelpFeature feature) async {
    try {
      final preferences = await _preferencesProvider();
      return await preferences.remove(keyFor(feature));
    } catch (_) {
      return false;
    }
  }
}
