import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/arena_game_models.dart';
import '../services/arena_game_haptics.dart';

enum ArenaGraphicsPreference { automatic, vivid, batterySaver }

class _ArenaOutcome {
  final int difficultyIndex;
  final bool won;

  const _ArenaOutcome({required this.difficultyIndex, required this.won});

  Map<String, Object> toJson() => {
        'difficulty': difficultyIndex,
        'won': won,
      };

  static _ArenaOutcome? fromJson(Object? value) {
    if (value is! Map) return null;
    final difficulty = value['difficulty'];
    final won = value['won'];
    if (difficulty is! num || won is! bool) return null;
    return _ArenaOutcome(
      difficultyIndex:
          difficulty.toInt().clamp(0, ArenaDifficulty.values.length - 1),
      won: won,
    );
  }
}

/// Offline-only presentation and learning preferences for the arena games.
/// It stores no account data, names, prayer activity, or social information.
class ArenaExperienceProvider extends ChangeNotifier {
  ArenaExperienceProvider({
    Future<SharedPreferences> Function()? preferencesProvider,
  }) : _preferencesProvider =
            preferencesProvider ?? SharedPreferences.getInstance;

  static const String storageKey = 'firdaws_arena_experience_v1';
  static const int _maxOutcomesPerEngine = 12;

  final Future<SharedPreferences> Function() _preferencesProvider;
  SharedPreferences? _preferences;
  bool _initialized = false;
  bool _preserveExistingSave = false;
  bool _adaptiveDifficultyEnabled = true;
  bool _gameHapticsEnabled = true;
  bool _gameVisualEffectsEnabled = true;
  ArenaGraphicsPreference _graphicsPreference =
      ArenaGraphicsPreference.automatic;
  final Set<String> _tutorialsSeen = {};
  final Map<String, List<_ArenaOutcome>> _outcomesByEngine = {};

  bool get isInitialized => _initialized;
  bool get adaptiveDifficultyEnabled => _adaptiveDifficultyEnabled;
  bool get gameHapticsEnabled => _gameHapticsEnabled;
  bool get gameVisualEffectsEnabled => _gameVisualEffectsEnabled;
  ArenaGraphicsPreference get graphicsPreference => _graphicsPreference;

  Future<void> init() async {
    if (_initialized) return;
    try {
      _preferences = await _preferencesProvider();
      final raw = _preferences!.getString(storageKey);
      if (raw != null && raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map && decoded['version'] == 1) {
            _adaptiveDifficultyEnabled =
                decoded['adaptiveDifficultyEnabled'] as bool? ?? true;
            _gameHapticsEnabled =
                decoded['gameHapticsEnabled'] as bool? ?? true;
            _gameVisualEffectsEnabled =
                decoded['gameVisualEffectsEnabled'] as bool? ?? true;
            _graphicsPreference = ArenaGraphicsPreference.values.firstWhere(
              (preference) => preference.name == decoded['graphicsPreference'],
              orElse: () => ArenaGraphicsPreference.automatic,
            );
            final tutorials = decoded['tutorialsSeen'];
            if (tutorials is List) {
              final knownEngines =
                  ArenaEngineType.values.map((engine) => engine.name).toSet();
              _tutorialsSeen.addAll(
                  tutorials.whereType<String>().where(knownEngines.contains));
            }
            final outcomes = decoded['outcomesByEngine'];
            if (outcomes is Map) {
              for (final engine in ArenaEngineType.values) {
                final rawOutcomes = outcomes[engine.name];
                if (rawOutcomes is! List) continue;
                final parsed = rawOutcomes
                    .map(_ArenaOutcome.fromJson)
                    .whereType<_ArenaOutcome>()
                    .toList();
                _outcomesByEngine[engine.name] =
                    parsed.take(_maxOutcomesPerEngine).toList();
              }
            }
          } else {
            _preserveExistingSave = true;
          }
        } catch (_) {
          // Preserve malformed or newer data rather than replacing it.
          _preserveExistingSave = true;
        }
      }
    } catch (_) {
      // Optional game preferences must never block app startup.
      _preserveExistingSave = true;
    }
    _initialized = true;
    ArenaGameHaptics.setEnabled(_gameHapticsEnabled);
    await _persist();
    notifyListeners();
  }

  /// Deletes personal game learning/progress from memory and persistent state,
  /// preserving arena presentation/accessibility controls. No prayer, worship,
  /// location, alarm, or unrelated preference key is read or removed. This
  /// provider has no recovery snapshot key.
  Future<void> clearPersonalProgress() async {
    await init();
    if (_preserveExistingSave) {
      throw StateError(
        'Arena save format is unrecognized; refusing to overwrite it during scoped deletion.',
      );
    }
    _tutorialsSeen.clear();
    _outcomesByEngine.clear();
    _preserveExistingSave = false;
    await _persist(throwOnFailure: true);
    notifyListeners();
  }

  bool hasSeenTutorial(ArenaEngineType engine) =>
      _tutorialsSeen.contains(engine.name);

  Future<void> markTutorialSeen(ArenaEngineType engine) async {
    await init();
    if (!_tutorialsSeen.add(engine.name)) return;
    await _persist();
    notifyListeners();
  }

  Future<void> setAdaptiveDifficultyEnabled(bool enabled) async {
    await init();
    if (_adaptiveDifficultyEnabled == enabled) return;
    _adaptiveDifficultyEnabled = enabled;
    await _persist();
    notifyListeners();
  }

  Future<void> setGameHapticsEnabled(bool enabled) async {
    await init();
    if (_gameHapticsEnabled == enabled) return;
    _gameHapticsEnabled = enabled;
    ArenaGameHaptics.setEnabled(enabled);
    await _persist();
    notifyListeners();
  }

  Future<void> setGameVisualEffectsEnabled(bool enabled) async {
    await init();
    if (_gameVisualEffectsEnabled == enabled) return;
    _gameVisualEffectsEnabled = enabled;
    await _persist();
    notifyListeners();
  }

  Future<void> setGraphicsPreference(
    ArenaGraphicsPreference preference,
  ) async {
    await init();
    if (_graphicsPreference == preference) return;
    _graphicsPreference = preference;
    await _persist();
    notifyListeners();
  }

  bool useBatterySaverFor({
    required double logicalWidth,
    required double devicePixelRatio,
  }) {
    return switch (_graphicsPreference) {
      ArenaGraphicsPreference.batterySaver => true,
      ArenaGraphicsPreference.vivid => false,
      ArenaGraphicsPreference.automatic =>
        logicalWidth < 360 || devicePixelRatio >= 3.5,
    };
  }

  ArenaDifficulty suggestedDifficulty(
    ArenaEngineType engine, {
    ArenaDifficulty fallback = ArenaDifficulty.medium,
  }) {
    if (!_adaptiveDifficultyEnabled) return fallback;
    final outcomes = _outcomesByEngine[engine.name];
    if (outcomes == null || outcomes.length < 3) return fallback;

    final currentIndex = outcomes.last.difficultyIndex;
    var sameLevelWins = 0;
    var sameLevelCount = 0;
    for (final outcome in outcomes.reversed) {
      if (outcome.difficultyIndex != currentIndex || sameLevelCount == 3) break;
      sameLevelCount++;
      if (outcome.won) sameLevelWins++;
    }
    if (sameLevelCount < 3) return ArenaDifficulty.values[currentIndex];
    if (sameLevelWins == 3 &&
        currentIndex < ArenaDifficulty.values.length - 1) {
      return ArenaDifficulty.values[currentIndex + 1];
    }
    if (sameLevelWins == 0 && currentIndex > 0) {
      return ArenaDifficulty.values[currentIndex - 1];
    }
    return ArenaDifficulty.values[currentIndex];
  }

  Future<void> recordVirtualRivalOutcome({
    required ArenaEngineType engine,
    required ArenaDifficulty difficulty,
    required bool won,
  }) async {
    await init();
    final outcomes = _outcomesByEngine.putIfAbsent(engine.name, () => []);
    outcomes.add(
      _ArenaOutcome(
        difficultyIndex: difficulty.index,
        won: won,
      ),
    );
    if (outcomes.length > _maxOutcomesPerEngine) {
      outcomes.removeRange(0, outcomes.length - _maxOutcomesPerEngine);
    }
    await _persist();
    notifyListeners();
  }

  Future<void> _persist({bool throwOnFailure = false}) async {
    if (_preserveExistingSave) {
      if (throwOnFailure) {
        throw StateError('Arena progress was not cleared from local storage.');
      }
      return;
    }
    try {
      final preferences = _preferences ?? await _preferencesProvider();
      _preferences = preferences;
      final saved = await preferences.setString(
        storageKey,
        jsonEncode({
          'version': 1,
          'adaptiveDifficultyEnabled': _adaptiveDifficultyEnabled,
          'gameHapticsEnabled': _gameHapticsEnabled,
          'gameVisualEffectsEnabled': _gameVisualEffectsEnabled,
          'graphicsPreference': _graphicsPreference.name,
          'tutorialsSeen': _tutorialsSeen.toList()..sort(),
          'outcomesByEngine': {
            for (final entry in _outcomesByEngine.entries)
              entry.key:
                  entry.value.map((outcome) => outcome.toJson()).toList(),
          },
        }),
      );
      if (!saved && throwOnFailure) {
        throw StateError('Arena progress was not cleared from local storage.');
      }
    } catch (_) {
      // Keep presentation settings best-effort and local-only.
      if (throwOnFailure) rethrow;
    }
  }
}
