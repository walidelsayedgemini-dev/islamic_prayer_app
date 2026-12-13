import 'package:shared_preferences/shared_preferences.dart';

/// Persists only known theme keys so stale or malformed backup values cannot
/// create gallery entries that are not part of the bundled catalog.
class ThemeFavoritesStore {
  static const storageKey = 'theme_favorites_v1';

  const ThemeFavoritesStore();

  String canonicalKey(String key) => key == 'emerald' ? 'emerald_gold' : key;

  Set<String> validate(Iterable<String> keys, Iterable<String> validKeys) {
    final valid = validKeys.map(canonicalKey).toSet();
    return keys.map(canonicalKey).where(valid.contains).toSet();
  }

  Set<String> read(SharedPreferences prefs, Iterable<String> validKeys) {
    return validate(prefs.getStringList(storageKey) ?? const [], validKeys);
  }

  Future<bool> write(SharedPreferences prefs, Iterable<String> keys,
      Iterable<String> validKeys) {
    final cleaned = validate(keys, validKeys).toList()..sort();
    return prefs.setStringList(storageKey, cleaned);
  }
}
