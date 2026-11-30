import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/models/arena_games_catalog.dart';
import 'package:islamic_prayer_app/providers/arena_experience_provider.dart';
import 'package:islamic_prayer_app/providers/family_challenge_provider.dart';
import 'package:islamic_prayer_app/providers/game_journey_provider.dart';
import 'package:islamic_prayer_app/providers/hasanat_provider.dart';
import 'package:islamic_prayer_app/providers/jannati_provider.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/arena_game_play_screen.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
      'first-use tutorial can be skipped and mobile match can pause/resume',
      (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
          ChangeNotifierProvider(create: (_) => FamilyChallengeProvider()),
          ChangeNotifierProvider(create: (_) => GameJourneyProvider()),
          ChangeNotifierProvider(create: (_) => HasanatProvider()),
          ChangeNotifierProvider(create: (_) => JannatiProvider()),
          ChangeNotifierProvider(
            create: (_) => ArenaExperienceProvider()..init(),
          ),
        ],
        child: MaterialApp(
          home: ArenaGamePlayScreen(game: ArenaGamesCatalog.allGames.first),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    await tester.tap(find.text('ابدأ الجولة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('قبل أن تبدأ'), findsOneWidget);

    await tester.tap(find.text('تخطّي الشرح وابدأ'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byTooltip('إيقاف الجولة مؤقتًا'), findsOneWidget);

    await tester.tap(find.byTooltip('إيقاف الجولة مؤقتًا'));
    await tester.pumpAndSettle();
    expect(find.text('الجولة متوقفة مؤقتًا'), findsOneWidget);

    await tester.tap(find.text('استكمال الجولة'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('الجولة متوقفة مؤقتًا'), findsNothing);
    expect(find.byTooltip('إيقاف الجولة مؤقتًا'), findsOneWidget);
  });
}
