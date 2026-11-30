import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/models/arena_game_models.dart';
import 'package:islamic_prayer_app/providers/game_journey_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DateTime now;
  late SharedPreferences preferences;

  setUp(() async {
    now = DateTime(2026, 11, 30, 9); // Monday, local calendar week start.
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
  });

  GameJourneyProvider createJourney() => GameJourneyProvider(
        preferencesProvider: () async => preferences,
        clock: () => now,
      );

  test('weekly quests count completed games without requiring consecutive days',
      () async {
    final journey = createJourney();
    await journey.init();

    await journey.recordMatchCompleted(
      gameId: 'game_03',
      engineId: ArenaEngineType.memory3D.name,
    );
    expect(journey.weeklyCompletedRounds, 1);
    expect(journey.weeklyDifferentGames, 1);
    expect(journey.weeklyDifferentEngines, 1);
    expect(journey.completedJourneyStages, 1);
    expect(journey.isStageUnlocked(GameJourneyProvider.stages[1]), isTrue);

    now = DateTime(2026, 12, 2, 18); // A gap of two days is allowed.
    await journey.recordMatchCompleted(
      gameId: 'game_06',
      engineId: ArenaEngineType.astrolabe3D.name,
    );

    expect(journey.weeklyCompletedRounds, 2);
    expect(journey.weeklyDifferentGames, 2);
    expect(journey.weeklyDifferentEngines, 2);
    expect(journey.weeklyQuests[0].metric, JourneyQuestMetric.completedRounds);
    expect(journey.weeklyQuests[1].metric, JourneyQuestMetric.differentGames);
    expect(journey.weeklyQuests[2].metric, JourneyQuestMetric.differentEngines);
    expect(journey.nextStage?.id, GameJourneyProvider.stages[2].id);

    for (final gameAndEngine in [
      ('game_02', ArenaEngineType.runner3D),
      ('game_08', ArenaEngineType.target3D),
    ]) {
      await journey.recordMatchCompleted(
        gameId: gameAndEngine.$1,
        engineId: gameAndEngine.$2.name,
      );
    }
    for (final quest in journey.weeklyQuests) {
      expect(journey.canClaimQuest(quest), isTrue);
      expect(await journey.claimWeeklyQuest(quest.id), isTrue);
      expect(await journey.claimWeeklyQuest(quest.id), isFalse);
    }
    expect(journey.unlockedEmblemIds.length, greaterThan(1));
    journey.dispose();
  });

  test('game progress persists but weekly tasks reset at Monday boundary',
      () async {
    final journey = createJourney();
    await journey.init();
    await journey.recordMatchCompleted(
      gameId: 'game_03',
      engineId: ArenaEngineType.memory3D.name,
    );
    final saved =
        jsonDecode(preferences.getString(GameJourneyProvider.storageKey)!)
            as Map<String, dynamic>;
    expect(saved['completedStages'],
        contains(GameJourneyProvider.stages.first.id));
    journey.dispose();

    now = DateTime(2026, 12, 7, 1); // Following Monday, no streak penalty.
    final previousTargets =
        journey.weeklyQuests.map((quest) => quest.target).toList();
    final restored = createJourney();
    await restored.init();

    expect(restored.weeklyCompletedRounds, 0);
    expect(restored.weeklyDifferentGames, 0);
    expect(restored.completedJourneyStages, 1);
    expect(restored.nextStage?.id, GameJourneyProvider.stages[1].id);
    expect(restored.weekStartDate, DateTime(2026, 12, 7));
    expect(
      restored.weeklyQuests.map((quest) => quest.target).toList(),
      isNot(previousTargets),
    );
    restored.dispose();
  });

  test('unknown game or engine IDs cannot corrupt journey counters', () async {
    final journey = createJourney();
    await journey.init();
    await journey.recordMatchCompleted(gameId: '../bad', engineId: 'invalid');

    expect(journey.weeklyCompletedRounds, 0);
    expect(journey.completedJourneyStages, 0);
    journey.dispose();
  });

  test('malformed and newer saves are preserved instead of overwritten',
      () async {
    for (final raw in [
      '{not-json',
      '{"version":2,"futureProgress":["keep-me"]}',
    ]) {
      await preferences.setString(GameJourneyProvider.storageKey, raw);
      final journey = createJourney();
      await journey.init();

      expect(journey.persistenceUnavailable, isTrue);
      await journey.recordMatchCompleted(
        gameId: 'game_03',
        engineId: ArenaEngineType.memory3D.name,
      );
      expect(preferences.getString(GameJourneyProvider.storageKey), raw);
      journey.dispose();
    }
  });

  test('preference-store failures do not throw during optional initialization',
      () async {
    final journey = GameJourneyProvider(
      preferencesProvider: () async => throw StateError('storage unavailable'),
      clock: () => now,
    );

    await expectLater(journey.init(), completes);
    expect(journey.isInitialized, isTrue);
    expect(journey.persistenceUnavailable, isTrue);
    journey.dispose();
  });
}
