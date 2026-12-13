import 'package:shared_preferences/shared_preferences.dart';

import '../models/quran_reading_preferences.dart';

/// Persists reader typography without changing any Quran content or progress.
class QuranReadingPreferencesStore {
  static const String fontSizeKey = QuranReadingPreferencesStoreKeys.fontSize;
  static const String lineSpacingKey =
      QuranReadingPreferencesStoreKeys.lineSpacing;

  /// Stable keys for backup reviewers and future backup registration.
  static const List<String> backupKeys = QuranReadingPreferencesStoreKeys.all;

  const QuranReadingPreferencesStore._();

  static Future<QuranReadingPreferences> load() async {
    final prefs = await SharedPreferences.getInstance();
    return QuranReadingPreferences(
      fontSize: _readNumber(prefs, fontSizeKey) ??
          QuranReadingPreferences.defaultFontSize,
      lineSpacing: _readNumber(prefs, lineSpacingKey) ??
          QuranReadingPreferences.defaultLineSpacing,
    ).validated;
  }

  static Future<void> save(QuranReadingPreferences preferences) async {
    final validated = preferences.validated;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(fontSizeKey, validated.fontSize);
    await prefs.setDouble(lineSpacingKey, validated.lineSpacing);
  }

  static double? _readNumber(SharedPreferences prefs, String key) {
    final raw = prefs.get(key);
    if (raw is num) {
      final value = raw.toDouble();
      return value.isFinite ? value : null;
    }
    return null;
  }
}
