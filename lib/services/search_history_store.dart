import 'package:shared_preferences/shared_preferences.dart';

/// Stores only successfully submitted or selected search queries on-device.
///
/// The store is intentionally bounded and best-effort: search remains usable if
/// local preferences are unavailable. It never performs network work.
class SearchHistoryStore {
  static const String storageKey = 'firdaws_unified_search_history_v1';
  static const int maxEntries = 8;

  SearchHistoryStore({
    Future<SharedPreferences> Function()? preferencesProvider,
  }) : _preferencesProvider =
            preferencesProvider ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferencesProvider;
  SharedPreferences? _preferences;
  List<String> _entries = const [];
  bool _initialized = false;

  bool get isInitialized => _initialized;
  List<String> get entries => List.unmodifiable(_entries);

  Future<List<String>> load() async {
    if (_initialized) return entries;
    try {
      _preferences = await _preferencesProvider();
      _entries = _sanitize(_preferences!.getStringList(storageKey) ?? const []);
    } catch (_) {
      _entries = const [];
    }
    _initialized = true;
    return entries;
  }

  Future<List<String>> add(String query) async {
    await load();
    final value = query.trim();
    if (value.isEmpty) return entries;
    _entries = <String>[
      value,
      ..._entries.where((entry) => entry != value),
    ].take(maxEntries).toList(growable: false);
    await _persist();
    return entries;
  }

  Future<List<String>> remove(String query) async {
    await load();
    _entries =
        _entries.where((entry) => entry != query).toList(growable: false);
    await _persist();
    return entries;
  }

  Future<void> clear() async {
    await load();
    _entries = const [];
    await _persist();
  }

  List<String> _sanitize(Iterable<String> raw) {
    final result = <String>[];
    for (final entry in raw) {
      final value = entry.trim();
      if (value.isEmpty || result.contains(value)) continue;
      result.add(value);
      if (result.length == maxEntries) break;
    }
    return result;
  }

  Future<void> _persist() async {
    final preferences = _preferences;
    if (preferences == null) return;
    try {
      await preferences.setStringList(storageKey, _entries);
    } catch (_) {
      // Best effort only; the current in-memory history remains available.
    }
  }
}
