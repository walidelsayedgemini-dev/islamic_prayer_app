import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/models/arena_game_models.dart';
import 'package:islamic_prayer_app/providers/arena_experience_provider.dart';
import 'package:islamic_prayer_app/providers/family_challenge_provider.dart';
import 'package:islamic_prayer_app/providers/game_journey_provider.dart';
import 'package:islamic_prayer_app/screens/privacy_data_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'scoped deletion requires confirmation, preserves unrelated data and does not resurrect progress',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ArenaExperienceProvider.storageKey: jsonEncode(<String, Object?>{
          'version': 1,
          'adaptiveDifficultyEnabled': true,
          'gameHapticsEnabled': true,
          'gameVisualEffectsEnabled': true,
          'graphicsPreference': 'automatic',
          'tutorialsSeen': <String>['memory3D'],
          'outcomesByEngine': <String, Object?>{
            'memory3D': <Object?>[
              <String, Object>{'difficulty': 1, 'won': false},
            ],
          },
        }),
        GameJourneyProvider.storageKey: jsonEncode(<String, Object?>{
          'version': 1,
          'completedStages': <String>['journey_memory_gate'],
          'unlockedEmblems': <String>['stage_journey_memory_gate'],
          'equippedEmblemId': 'stage_journey_memory_gate',
          'weekly': <String, Object?>{
            'weekKey': '2026-11-30',
            'rounds': 4,
            'gameIds': <String>['game_03'],
            'engineIds': <String>['memory3D'],
            'claimedQuestIds': <String>[],
          },
        }),
        FamilyChallengeProvider.storageKey: jsonEncode(<String, Object?>{
          'userTasbihCount': 41,
          'userChampionScore': 310,
          'userWins': 2,
          'userLosses': 1,
          'phraseCounter': 3,
          'selectedRivalId': 'private_member',
          'customGroupName': 'Private group name',
          'lastMatchPhrase': 'private last match',
          'lastMatchWon': true,
          'lastRivalName': 'Private person',
          'lastModeTitle': 'private mode',
          'members': <Object?>[
            <String, Object?>{
              'id': 'private_member',
              'name': 'Private person',
              'group': 'friend',
              'relationLabel': 'Private relation',
              'avatarEmoji': '🌟',
              'customPhotoBase64': 'private-photo-bytes',
              'networkPhotoUrl': 'https://example.invalid/private-photo',
            },
          ],
          'history': <Object?>[
            <String, Object?>{
              'id': 'private_match',
              'rivalId': 'private_member',
              'rivalName': 'Private person',
              'modeTitle': 'private mode',
              'userScore': 12,
              'rivalScore': 9,
              'won': true,
              'phraseShown': 'private match phrase',
              'timestampIso': '2026-11-30T10:00:00.000',
            },
          ],
        }),
        FamilyChallengeProvider.recoverySnapshotKey:
            '{"members":[{"name":"snapshot-only private name"}],"history":[]}',
        FamilyChallengeProvider.userTasbihCountKey: 41,
        'firdaws_prayer_logs':
            '{"2026-11-30":{"dailyNote":"prayer note stays local"}}',
        'firdaws_total_dhikr': 987,
        'lat': 24.7,
        'lng': 46.6,
        'adhan_voice': 'madinah',
        'reminder_quiet_enabled_v1': true,
        'unrelated_local_value': 'keep this value',
      });
      final preferences = await SharedPreferences.getInstance();
      final arena = ArenaExperienceProvider(
        preferencesProvider: () async => preferences,
      );
      final journey = GameJourneyProvider(
        preferencesProvider: () async => preferences,
        clock: () => DateTime(2026, 11, 30, 9),
      );
      final family = FamilyChallengeProvider();

      await arena.init();
      await journey.init();
      await family.init();
      expect(arena.hasSeenTutorial(ArenaEngineType.memory3D), isTrue);
      expect(journey.completedJourneyStages, 1);
      expect(family.members.any((member) => member.name == 'Private person'),
          isTrue);
      expect(family.history, hasLength(1));

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ArenaExperienceProvider>.value(value: arena),
            ChangeNotifierProvider<GameJourneyProvider>.value(value: journey),
            ChangeNotifierProvider<FamilyChallengeProvider>.value(
              value: family,
            ),
          ],
          child: const MaterialApp(home: PrivacyDataScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('مسح بيانات الألعاب الشخصية'));
      await tester.tap(find.text('مسح بيانات الألعاب الشخصية'));
      await tester.pumpAndSettle();
      expect(find.text('حذف تقدّم الألعاب؟'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(
          preferences.getString(ArenaExperienceProvider.storageKey), isNotNull);

      await tester.ensureVisible(find.text('مسح بيانات الألعاب الشخصية'));
      await tester.tap(find.text('مسح بيانات الألعاب الشخصية'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تأكيد الحذف'));
      await tester.pumpAndSettle();
      final clearedArenaData = jsonDecode(
        preferences.getString(ArenaExperienceProvider.storageKey)!,
      ) as Map<String, dynamic>;
      expect(clearedArenaData['tutorialsSeen'], isEmpty);
      expect(clearedArenaData['outcomesByEngine'], isEmpty);
      expect(clearedArenaData['gameHapticsEnabled'], isTrue);
      expect(preferences.getString(GameJourneyProvider.storageKey), isNull);
      expect(arena.hasSeenTutorial(ArenaEngineType.memory3D), isFalse);
      expect(journey.completedJourneyStages, 0);

      await tester.ensureVisible(find.text('حذف أسماء وسجل تحدي العائلة'));
      await tester.tap(find.text('حذف أسماء وسجل تحدي العائلة'));
      await tester.pumpAndSettle();
      expect(find.text('حذف أسماء وسجل تحدي العائلة؟'), findsOneWidget);
      await tester.tap(find.text('تأكيد الحذف'));
      await tester.pumpAndSettle();

      expect(family.members, isEmpty);
      expect(family.history, isEmpty);
      expect(family.lastRivalName, isNull);
      expect(preferences.getString(FamilyChallengeProvider.storageKey), isNull);
      expect(
        preferences.getString(FamilyChallengeProvider.recoverySnapshotKey),
        isNull,
      );
      expect(preferences.getBool(FamilyChallengeProvider.deletionMarkerKey),
          isTrue);

      expect(preferences.getString('firdaws_prayer_logs'),
          contains('prayer note stays local'));
      expect(preferences.getInt('firdaws_total_dhikr'), 987);
      expect(preferences.getDouble('lat'), 24.7);
      expect(preferences.getDouble('lng'), 46.6);
      expect(preferences.getString('adhan_voice'), 'madinah');
      expect(preferences.getBool('reminder_quiet_enabled_v1'), isTrue);
      expect(preferences.getString('unrelated_local_value'), 'keep this value');
      expect(
          preferences.getInt(FamilyChallengeProvider.userTasbihCountKey), 41);
      expect(family.userTasbihCount, 41);

      final restoredArena = ArenaExperienceProvider(
        preferencesProvider: () async => preferences,
      );
      final restoredJourney = GameJourneyProvider(
        preferencesProvider: () async => preferences,
        clock: () => DateTime(2026, 11, 30, 9),
      );
      final restoredFamily = FamilyChallengeProvider();
      await restoredArena.init();
      await restoredJourney.init();
      await restoredFamily.init();

      expect(restoredArena.hasSeenTutorial(ArenaEngineType.memory3D), isFalse);
      expect(restoredJourney.completedJourneyStages, 0);
      expect(restoredFamily.members, isEmpty);
      expect(restoredFamily.history, isEmpty);
      expect(restoredFamily.userTasbihCount, 41);

      await tester.pumpWidget(const SizedBox.shrink());
      arena.dispose();
      journey.dispose();
      family.dispose();
      restoredArena.dispose();
      restoredJourney.dispose();
      restoredFamily.dispose();
    },
  );
}
