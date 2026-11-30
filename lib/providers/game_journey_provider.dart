import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/arena_game_models.dart';
import '../models/arena_games_catalog.dart';

class GameJourneyStage {
  final String id;
  final String gameId;
  final String title;
  final String guidance;
  final String rewardTitle;

  const GameJourneyStage({
    required this.id,
    required this.gameId,
    required this.title,
    required this.guidance,
    required this.rewardTitle,
  });

  ArenaGameDefinition get game => ArenaGamesCatalog.byId(gameId);
}

enum JourneyQuestMetric { completedRounds, differentGames, differentEngines }

class GameJourneyQuest {
  final String id;
  final String title;
  final String description;
  final int target;
  final JourneyQuestMetric metric;
  final String emblemName;

  const GameJourneyQuest({
    required this.id,
    required this.title,
    required this.description,
    required this.target,
    required this.metric,
    required this.emblemName,
  });
}

/// Optional game-only progression. This provider never reads prayer records,
/// religious practice counters, or prayer streaks.
class GameJourneyProvider extends ChangeNotifier {
  GameJourneyProvider({
    Future<SharedPreferences> Function()? preferencesProvider,
    DateTime Function()? clock,
  })  : _preferencesProvider =
            preferencesProvider ?? SharedPreferences.getInstance,
        _clock = clock ?? DateTime.now;

  static const String storageKey = 'firdaws_game_journey_v1';
  static const int _maxStoredEmblems = 120;

  static const List<GameJourneyStage> stages = [
    GameJourneyStage(
      id: 'journey_memory_gate',
      gameId: 'game_03',
      title: 'بوابة الذاكرة',
      guidance: 'اكتشف لعبة الذاكرة، وتعلّم إيقاعها على راحتك.',
      rewardTitle: 'شارة مستكشف الذاكرة',
    ),
    GameJourneyStage(
      id: 'journey_stargazer',
      gameId: 'game_06',
      title: 'مرصد النجوم',
      guidance: 'جرّب محرك الأسطرلاب وافتح الطريق للمرحلة التالية.',
      rewardTitle: 'شارة راصد النجوم',
    ),
    GameJourneyStage(
      id: 'journey_silk_road',
      gameId: 'game_09',
      title: 'طريق الحكمة',
      guidance: 'اختر مستوى الصعوبة الذي يلائمك؛ الفوز ليس شرطاً للتقدم.',
      rewardTitle: 'شارة رفيق الطريق',
    ),
    GameJourneyStage(
      id: 'journey_words',
      gameId: 'game_13',
      title: 'مجلس البيان',
      guidance: 'جرّب تحدّي الكلمات، ويمكنك التوقف والعودة في أي وقت.',
      rewardTitle: 'شارة صديق الكلمات',
    ),
    GameJourneyStage(
      id: 'journey_rhythm',
      gameId: 'game_24',
      title: 'إيقاع العطاء',
      guidance: 'أكمل آخر محطة لتفتح شارة ختام الرحلة.',
      rewardTitle: 'شارة ختام الرحلة',
    ),
  ];

  List<GameJourneyQuest> get weeklyQuests {
    final start = _parseWeekKey(_weekKey) ?? _weekStart(_clock());
    final epoch = DateTime(2024, 1, 1);
    final rotation = (start.difference(epoch).inDays ~/ 7) % 6;
    const roundTargets = [2, 3, 4, 2, 4, 3];
    const gameTargets = [2, 3, 2, 4, 3, 4];
    const engineTargets = [2, 2, 3, 3, 4, 2];
    final rounds = roundTargets[rotation];
    final games = gameTargets[rotation];
    final engines = engineTargets[rotation];
    return [
      GameJourneyQuest(
        id: 'two_rounds',
        title: 'جولات على مهل',
        description: 'أكمل $rounds جولات في أي لعبة من ألعاب الصالة.',
        target: rounds,
        metric: JourneyQuestMetric.completedRounds,
        emblemName: 'شارة المثابرة',
      ),
      GameJourneyQuest(
        id: 'two_games',
        title: 'بوابات مختلفة',
        description:
            'جرّب $games ألعاب مختلفة؛ لا يشترط الفوز أو اللعب يومياً.',
        target: games,
        metric: JourneyQuestMetric.differentGames,
        emblemName: 'شارة الاستكشاف',
      ),
      GameJourneyQuest(
        id: 'two_engines',
        title: 'تجربة متنوعة',
        description: 'استكشف $engines محركات لعب مختلفة خلال الأسبوع.',
        target: engines,
        metric: JourneyQuestMetric.differentEngines,
        emblemName: 'شارة التنوع',
      ),
    ];
  }

  static const Map<String, String> _seasonNames = {
    '0': 'موسم البدايات',
    '1': 'موسم الاكتشاف',
    '2': 'موسم الصحبة',
    '3': 'موسم الأفق',
  };

  final Future<SharedPreferences> Function() _preferencesProvider;
  final DateTime Function() _clock;
  final Set<String> _completedStageIds = {};
  final Set<String> _unlockedEmblemIds = {'emblem_starter'};
  final Set<String> _weeklyGameIds = {};
  final Set<String> _weeklyEngineIds = {};
  final Set<String> _weeklyClaimedQuestIds = {};

  SharedPreferences? _preferences;
  bool _initialized = false;
  bool _preserveExistingSave = false;
  bool _persistenceUnavailable = false;
  String _weekKey = '';
  int _weeklyCompletedRounds = 0;
  String _equippedEmblemId = 'emblem_starter';

  bool get isInitialized => _initialized;
  bool get persistenceUnavailable => _persistenceUnavailable;
  String get weekKey => _weekKey;
  int get weeklyCompletedRounds => _weeklyCompletedRounds;
  int get weeklyDifferentGames => _weeklyGameIds.length;
  int get weeklyDifferentEngines => _weeklyEngineIds.length;
  int get completedJourneyStages => _completedStageIds.length;
  int get totalJourneyStages => stages.length;
  double get journeyProgress => completedJourneyStages / totalJourneyStages;
  String get equippedEmblemId => _equippedEmblemId;
  Set<String> get unlockedEmblemIds => Set.unmodifiable(_unlockedEmblemIds);
  Set<String> get completedStageIds => Set.unmodifiable(_completedStageIds);
  Set<String> get weeklyClaimedQuestIds =>
      Set.unmodifiable(_weeklyClaimedQuestIds);

  GameJourneyStage? get nextStage {
    for (final stage in stages) {
      if (!_completedStageIds.contains(stage.id)) return stage;
    }
    return null;
  }

  bool isStageUnlocked(GameJourneyStage stage) {
    final index = stages.indexOf(stage);
    return index >= 0 &&
        (index == 0 || _completedStageIds.contains(stages[index - 1].id));
  }

  int get seasonIndex {
    final start = _parseWeekKey(_weekKey) ?? _weekStart(_clock());
    final firstDay = DateTime(start.year, 1, 1);
    final weekOfYear =
        (start.difference(firstDay).inDays + firstDay.weekday - 1) ~/ 7;
    return (weekOfYear ~/ 4) % _seasonNames.length;
  }

  String get seasonName => _seasonNames[seasonIndex.toString()]!;

  DateTime get weekStartDate => _parseWeekKey(_weekKey) ?? _weekStart(_clock());
  DateTime get weekEndDate => weekStartDate.add(const Duration(days: 6));

  Future<void> refreshPeriod() async {
    await init();
    final previousWeek = _weekKey;
    _ensureCurrentWeek(_clock());
    if (_weekKey == previousWeek) return;
    await _persist();
    notifyListeners();
  }

  Future<void> init() async {
    if (_initialized) return;
    try {
      _preferences = await _preferencesProvider();
      final raw = _preferences!.getString(storageKey);
      if (raw != null && raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map && decoded['version'] == 1) {
            _completedStageIds
                .addAll(_validKnownStageIds(decoded['completedStages']));
            _unlockedEmblemIds
                .addAll(_validEmblemIds(decoded['unlockedEmblems']));
            final equipped = decoded['equippedEmblemId'];
            if (equipped is String && _unlockedEmblemIds.contains(equipped)) {
              _equippedEmblemId = equipped;
            }
            final weekly = decoded['weekly'];
            if (weekly is Map) {
              _weekKey = (weekly['weekKey'] as String?) ?? '';
              _weeklyCompletedRounds = _boundedInt(weekly['rounds'], 0, 100000);
              _weeklyGameIds.addAll(_validGameIds(weekly['gameIds']));
              _weeklyEngineIds.addAll(_validEngineIds(weekly['engineIds']));
              _weeklyClaimedQuestIds
                  .addAll(_validQuestIds(weekly['claimedQuestIds']));
            }
          } else {
            _preserveExistingSave = true;
          }
        } catch (_) {
          // Keep malformed or newer-format data intact for possible recovery.
          _preserveExistingSave = true;
        }
        _persistenceUnavailable = _preserveExistingSave;
      }
    } catch (_) {
      // Journey storage is optional; never let it block the app bootstrap.
      // When the existing value cannot be inspected, avoid replacing it.
      _preserveExistingSave = true;
      _persistenceUnavailable = true;
    }
    _ensureCurrentWeek(_clock());
    _initialized = true;
    await _persist();
    notifyListeners();
  }

  /// Clears game-journey state and its sole persistent key. There is no
  /// recovery snapshot for this provider, and unrelated preference keys are
  /// not modified.
  Future<void> clearPersonalProgress() async {
    final prefs = _preferences ?? await _preferencesProvider();
    _preferences = prefs;
    final removed = await prefs.remove(storageKey);
    if (!removed) {
      throw StateError('Game journey progress was not removed from storage.');
    }

    _completedStageIds.clear();
    _unlockedEmblemIds
      ..clear()
      ..add('emblem_starter');
    _weeklyGameIds.clear();
    _weeklyEngineIds.clear();
    _weeklyClaimedQuestIds.clear();
    _weekKey = _formatDate(_weekStart(_clock()));
    _weeklyCompletedRounds = 0;
    _equippedEmblemId = 'emblem_starter';
    _preserveExistingSave = false;
    _persistenceUnavailable = false;
    _initialized = true;
    notifyListeners();
  }

  int questProgress(GameJourneyQuest quest) => switch (quest.metric) {
        JourneyQuestMetric.completedRounds => _weeklyCompletedRounds,
        JourneyQuestMetric.differentGames => _weeklyGameIds.length,
        JourneyQuestMetric.differentEngines => _weeklyEngineIds.length,
      };

  bool isQuestClaimed(GameJourneyQuest quest) =>
      _weeklyClaimedQuestIds.contains(quest.id);

  bool canClaimQuest(GameJourneyQuest quest) =>
      !isQuestClaimed(quest) && questProgress(quest) >= quest.target;

  Future<bool> claimWeeklyQuest(String questId) async {
    await init();
    final quest = weeklyQuests.where((item) => item.id == questId).firstOrNull;
    if (quest == null || !canClaimQuest(quest)) return false;
    _weeklyClaimedQuestIds.add(quest.id);
    _unlockedEmblemIds.add('week_${_weekKey}_${quest.id}');
    _trimEmblems();
    await _persist();
    notifyListeners();
    return true;
  }

  Future<void> equipEmblem(String emblemId) async {
    await init();
    if (!_unlockedEmblemIds.contains(emblemId) ||
        _equippedEmblemId == emblemId) {
      return;
    }
    _equippedEmblemId = emblemId;
    await _persist();
    notifyListeners();
  }

  /// Records a finished round (win or loss); it never reads practice or prayer data.
  Future<void> recordMatchCompleted({
    required String gameId,
    required String engineId,
  }) async {
    await init();
    if (!ArenaGamesCatalog.allGames.any((game) => game.id == gameId) ||
        !ArenaEngineType.values.any((engine) => engine.name == engineId)) {
      return;
    }
    final now = _clock();
    _ensureCurrentWeek(now);
    _weeklyCompletedRounds = (_weeklyCompletedRounds + 1).clamp(0, 100000);
    _weeklyGameIds.add(gameId);
    _weeklyEngineIds.add(engineId);

    final stage = stages.where((item) => item.gameId == gameId).firstOrNull;
    if (stage != null && _isStageAvailable(stage)) {
      _completedStageIds.add(stage.id);
      _unlockedEmblemIds.add('stage_${stage.id}');
      if (_completedStageIds.length == stages.length) {
        _unlockedEmblemIds.add('emblem_journey_complete');
      }
    }
    _trimEmblems();
    await _persist();
    notifyListeners();
  }

  bool _isStageAvailable(GameJourneyStage stage) {
    final index = stages.indexOf(stage);
    if (index <= 0) return true;
    return _completedStageIds.contains(stages[index - 1].id);
  }

  void _ensureCurrentWeek(DateTime now) {
    final currentWeek = _formatDate(_weekStart(now));
    if (_weekKey == currentWeek) return;
    _weekKey = currentWeek;
    _weeklyCompletedRounds = 0;
    _weeklyGameIds.clear();
    _weeklyEngineIds.clear();
    _weeklyClaimedQuestIds.clear();
  }

  Future<void> _persist() async {
    if (_preserveExistingSave) {
      _persistenceUnavailable = true;
      return;
    }
    try {
      final prefs = _preferences ?? await _preferencesProvider();
      _preferences = prefs;
      await prefs.setString(
        storageKey,
        jsonEncode({
          'version': 1,
          'completedStages': _completedStageIds.toList()..sort(),
          'unlockedEmblems': _unlockedEmblemIds.toList()..sort(),
          'equippedEmblemId': _equippedEmblemId,
          'weekly': {
            'weekKey': _weekKey,
            'rounds': _weeklyCompletedRounds,
            'gameIds': _weeklyGameIds.toList()..sort(),
            'engineIds': _weeklyEngineIds.toList()..sort(),
            'claimedQuestIds': _weeklyClaimedQuestIds.toList()..sort(),
          },
        }),
      );
      _persistenceUnavailable = false;
    } catch (_) {
      // An optional progress write must not interrupt gameplay or startup.
      _persistenceUnavailable = true;
    }
  }

  void _trimEmblems() {
    if (_unlockedEmblemIds.length <= _maxStoredEmblems) return;
    final removable = _unlockedEmblemIds
        .where(
            (id) => id != 'emblem_starter' && id != 'emblem_journey_complete')
        .toList()
      ..sort();
    while (
        _unlockedEmblemIds.length > _maxStoredEmblems && removable.isNotEmpty) {
      final id = removable.removeAt(0);
      if (id != _equippedEmblemId) _unlockedEmblemIds.remove(id);
    }
  }

  Set<String> _validKnownStageIds(Object? raw) {
    if (raw is! List) return {};
    final known = stages.map((stage) => stage.id).toSet();
    return raw.whereType<String>().where(known.contains).toSet();
  }

  Set<String> _validGameIds(Object? raw) {
    if (raw is! List) return {};
    final known = ArenaGamesCatalog.allGames.map((game) => game.id).toSet();
    return raw.whereType<String>().where(known.contains).toSet();
  }

  Set<String> _validEngineIds(Object? raw) {
    if (raw is! List) return {};
    final known = ArenaEngineType.values.map((engine) => engine.name).toSet();
    return raw.whereType<String>().where(known.contains).toSet();
  }

  Set<String> _validQuestIds(Object? raw) {
    if (raw is! List) return {};
    final known = weeklyQuests.map((quest) => quest.id).toSet();
    return raw.whereType<String>().where(known.contains).toSet();
  }

  Set<String> _validEmblemIds(Object? raw) {
    if (raw is! List) return {};
    return raw
        .whereType<String>()
        .where((id) =>
            id.length <= 80 && RegExp(r'^[a-zA-Z0-9_:-]+$').hasMatch(id))
        .take(_maxStoredEmblems)
        .toSet();
  }

  static int _boundedInt(Object? value, int min, int max) {
    if (value is! num || !value.isFinite) return min;
    return value.toInt().clamp(min, max);
  }

  static DateTime _weekStart(DateTime date) {
    final localDate = DateTime(date.year, date.month, date.day);
    return localDate
        .subtract(Duration(days: localDate.weekday - DateTime.monday));
  }

  static DateTime? _parseWeekKey(String key) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(key)) return null;
    return DateTime.tryParse(key);
  }

  static String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  String emblemTitle(String id) {
    if (id == 'emblem_starter') return 'شارة البدايات';
    if (id == 'emblem_journey_complete') return 'شارة ختام الرحلة';
    for (final stage in stages) {
      if (id == 'stage_${stage.id}') return stage.rewardTitle;
    }
    for (final quest in weeklyQuests) {
      if (id.endsWith('_${quest.id}')) return quest.emblemName;
    }
    return 'ذكرى أسبوعية';
  }

  IconDataForEmblem emblemIcon(String id) {
    if (id == 'emblem_starter') return const IconDataForEmblem('✦', 'البداية');
    if (id == 'emblem_journey_complete') {
      return const IconDataForEmblem('✧', 'الختام');
    }
    if (id.contains('memory')) return const IconDataForEmblem('◈', 'ذاكرة');
    if (id.contains('stargazer')) return const IconDataForEmblem('☼', 'نجوم');
    if (id.contains('silk')) return const IconDataForEmblem('➶', 'طريق');
    if (id.contains('words')) return const IconDataForEmblem('❖', 'بيان');
    if (id.contains('rhythm')) return const IconDataForEmblem('♫', 'إيقاع');
    if (id.endsWith('two_rounds')) return const IconDataForEmblem('●', 'جولات');
    if (id.endsWith('two_games')) {
      return const IconDataForEmblem('⌘', 'استكشاف');
    }
    if (id.endsWith('two_engines')) return const IconDataForEmblem('◉', 'تنوع');
    return const IconDataForEmblem('✧', 'أسبوع');
  }

  static String formatDate(DateTime date) => _formatDate(date);
}

class IconDataForEmblem {
  final String glyph;
  final String label;
  const IconDataForEmblem(this.glyph, this.label);
}
