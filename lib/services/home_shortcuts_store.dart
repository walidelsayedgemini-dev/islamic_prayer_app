import 'package:shared_preferences/shared_preferences.dart';

/// تخزين محلي مستقل لترتيب اختصارات الصفحة الرئيسية.
class HomeShortcutsStore {
  static const String prefsKey = 'home_shortcuts_selection_v1';

  static const String quranId = 'quran';
  static const String azkarId = 'azkar';
  static const String qiblaId = 'qibla';
  static const String calendarId = 'calendar';
  static const String journeyId = 'journey';
  static const String arenaId = 'arena';
  static const String gameJourneyId = 'game_journey';

  static const List<String> allIds = <String>[
    quranId,
    azkarId,
    qiblaId,
    calendarId,
    journeyId,
    arenaId,
    gameJourneyId,
  ];

  static const List<String> defaultIds = <String>[
    quranId,
    azkarId,
    qiblaId,
    journeyId,
  ];

  /// يعيد ترتيبًا صالحًا، بلا تكرار، وبحد أقصى أربعة اختصارات.
  static List<String> sanitize(Iterable<String> ids) {
    final valid = allIds.toSet();
    final result = <String>[];
    for (final id in ids) {
      if (valid.contains(id) && !result.contains(id)) {
        result.add(id);
      }
      if (result.length == 4) break;
    }
    return result.isEmpty ? List<String>.of(defaultIds) : result;
  }

  /// يعيد null عندما لا توجد تفضيلات محفوظة بعد، لتبقى الافتراضيات واضحة.
  static Future<List<String>?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList(prefsKey);
      if (stored == null) return null;
      return sanitize(stored);
    } catch (_) {
      return null;
    }
  }

  static Future<bool> save(Iterable<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setStringList(prefsKey, sanitize(ids));
    } catch (_) {
      return false;
    }
  }
}
