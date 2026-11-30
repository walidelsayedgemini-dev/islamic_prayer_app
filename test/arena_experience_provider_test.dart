import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/models/arena_game_models.dart';
import 'package:islamic_prayer_app/providers/arena_experience_provider.dart';
import 'package:islamic_prayer_app/services/arena_game_haptics.dart';
import 'package:islamic_prayer_app/widgets/games/arena_match_pause_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences preferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
  });

  ArenaExperienceProvider createProvider() => ArenaExperienceProvider(
        preferencesProvider: () async => preferences,
      );

  test('tutorial completion is stored independently for each game engine',
      () async {
    final experience = createProvider();
    await experience.init();

    expect(experience.hasSeenTutorial(ArenaEngineType.memory3D), isFalse);
    await experience.markTutorialSeen(ArenaEngineType.memory3D);
    expect(experience.hasSeenTutorial(ArenaEngineType.memory3D), isTrue);
    expect(experience.hasSeenTutorial(ArenaEngineType.path3D), isFalse);

    final restored = createProvider();
    await restored.init();
    expect(restored.hasSeenTutorial(ArenaEngineType.memory3D), isTrue);
    expect(restored.hasSeenTutorial(ArenaEngineType.path3D), isFalse);
    experience.dispose();
    restored.dispose();
  });

  test(
      'adaptive difficulty needs repeated results and only records explicit outcomes',
      () async {
    final experience = createProvider();
    await experience.init();
    expect(
      experience.suggestedDifficulty(
        ArenaEngineType.runner3D,
        fallback: ArenaDifficulty.medium,
      ),
      ArenaDifficulty.medium,
    );

    for (var i = 0; i < 3; i++) {
      await experience.recordVirtualRivalOutcome(
        engine: ArenaEngineType.runner3D,
        difficulty: ArenaDifficulty.medium,
        won: false,
      );
    }
    expect(
      experience.suggestedDifficulty(ArenaEngineType.runner3D),
      ArenaDifficulty.easy,
    );

    for (var i = 0; i < 3; i++) {
      await experience.recordVirtualRivalOutcome(
        engine: ArenaEngineType.runner3D,
        difficulty: ArenaDifficulty.easy,
        won: true,
      );
    }
    expect(
      experience.suggestedDifficulty(ArenaEngineType.runner3D),
      ArenaDifficulty.medium,
    );
    await experience.setAdaptiveDifficultyEnabled(false);
    expect(
      experience.suggestedDifficulty(
        ArenaEngineType.runner3D,
        fallback: ArenaDifficulty.legendary,
      ),
      ArenaDifficulty.legendary,
    );
    experience.dispose();
  });

  test('game vibration and graphics preferences persist independently',
      () async {
    final experience = createProvider();
    await experience.init();
    await experience.setGameHapticsEnabled(false);
    await experience.setGameVisualEffectsEnabled(false);
    await experience.setGraphicsPreference(
      ArenaGraphicsPreference.batterySaver,
    );

    expect(ArenaGameHaptics.enabled, isFalse);
    expect(experience.gameVisualEffectsEnabled, isFalse);
    expect(
      experience.useBatterySaverFor(logicalWidth: 420, devicePixelRatio: 2),
      isTrue,
    );

    final restored = createProvider();
    await restored.init();
    expect(restored.gameHapticsEnabled, isFalse);
    expect(restored.gameVisualEffectsEnabled, isFalse);
    expect(restored.graphicsPreference, ArenaGraphicsPreference.batterySaver);
    experience.dispose();
    restored.dispose();
  });

  test('scoped deletion refuses to overwrite an unrecognized arena save',
      () async {
    const rawSave = '{"version":2,"gameHapticsEnabled":false}';
    await preferences.setString(ArenaExperienceProvider.storageKey, rawSave);
    final experience = createProvider();
    await experience.init();

    await expectLater(
      experience.clearPersonalProgress(),
      throwsA(isA<StateError>()),
    );
    expect(preferences.getString(ArenaExperienceProvider.storageKey), rawSave);
    experience.dispose();
  });

  testWidgets('scheduled game actions keep their remaining delay while paused',
      (tester) async {
    final scheduler = ArenaMatchScheduler(
      clock: () => tester.binding.clock.now(),
    );
    var fired = false;
    scheduler.schedule(const Duration(seconds: 1), () => fired = true);

    await tester.pump(const Duration(milliseconds: 400));
    scheduler.setPaused(true);
    await tester.pump(const Duration(seconds: 5));
    expect(fired, isFalse);

    scheduler.setPaused(false);
    await tester.pump(const Duration(milliseconds: 599));
    expect(fired, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    expect(fired, isTrue);
    scheduler.dispose();
  });
}
