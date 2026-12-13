import 'package:shared_preferences/shared_preferences.dart';

/// Local, bounded library state for the arena hub.
///
/// The store only knows about destination identifiers supplied by the hub. It
/// never reads or writes game progress, scores, player data, or provider state.
class ArenaLibraryStore {
  static const String favoritesStorageKey = 'firdaws_arena_favorite_ids_v1';
  static const String recentStorageKey = 'firdaws_arena_recent_ids_v1';
  static const int maxRecentCount = 6;

  ArenaLibraryStore({
    Future<SharedPreferences> Function()? preferencesProvider,
  }) : _preferencesProvider =
            preferencesProvider ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferencesProvider;
  SharedPreferences? _preferences;
  Set<String> _validIds = const {};
  final Set<String> _favoriteIds = <String>{};
  final List<String> _recentIds = <String>[];
  bool _initialized = false;

  bool get isInitialized => _initialized;

  Set<String> get favoriteIds => Set.unmodifiable(_favoriteIds);

  List<String> get recentIds => List.unmodifiable(_recentIds);

  bool isFavorite(String id) => _favoriteIds.contains(id);

  Future<void> init({required Iterable<String> validIds}) async {
    if (_initialized) return;
    _validIds = validIds.where((id) => id.isNotEmpty).toSet();

    try {
      _preferences = await _preferencesProvider();
      final preferences = _preferences!;
      _favoriteIds
        ..clear()
        ..addAll(
          (preferences.getStringList(favoritesStorageKey) ?? const [])
              .where(_validIds.contains),
        );
      _recentIds
        ..clear()
        ..addAll(_sanitizeRecent(
          preferences.getStringList(recentStorageKey) ?? const [],
        ));
      _initialized = true;
      await _persist();
    } catch (_) {
      // Library preferences are optional; the hub remains usable if storage
      // is unavailable on a platform or during an early app startup.
      _initialized = true;
    }
  }

  Future<bool> toggleFavorite(String id) async {
    _ensureInitialized();
    if (!_validIds.contains(id)) return false;

    if (_favoriteIds.contains(id)) {
      _favoriteIds.remove(id);
    } else {
      _favoriteIds.add(id);
    }
    await _persist();
    return _favoriteIds.contains(id);
  }

  Future<List<String>> recordRecent(String id) async {
    _ensureInitialized();
    if (!_validIds.contains(id)) return recentIds;

    _recentIds
      ..remove(id)
      ..insert(0, id);
    if (_recentIds.length > maxRecentCount) {
      _recentIds.removeRange(maxRecentCount, _recentIds.length);
    }
    await _persist();
    return recentIds;
  }

  List<String> _sanitizeRecent(Iterable<String> rawIds) {
    final sanitized = <String>[];
    for (final id in rawIds) {
      if (!_validIds.contains(id) || sanitized.contains(id)) continue;
      sanitized.add(id);
      if (sanitized.length == maxRecentCount) break;
    }
    return sanitized;
  }

  Future<void> _persist() async {
    final preferences = _preferences;
    if (preferences == null) return;
    try {
      await preferences.setStringList(
        favoritesStorageKey,
        _favoriteIds.toList()..sort(),
      );
      await preferences.setStringList(recentStorageKey, _recentIds);
    } catch (_) {
      // Best effort only: the in-memory library remains usable.
    }
  }

  void _ensureInitialized() {
    if (!_initialized) {
      throw StateError('ArenaLibraryStore.init must be called first.');
    }
  }
}
