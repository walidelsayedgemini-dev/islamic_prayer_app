import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/providers/family_challenge_provider.dart';
import 'package:islamic_prayer_app/providers/game_journey_provider.dart';
import 'package:islamic_prayer_app/screens/game_journey_screen.dart';
import 'package:islamic_prayer_app/theme/islamic_theme.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpJourney(
    WidgetTester tester,
    GameJourneyProvider journey, {
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<GameJourneyProvider>.value(value: journey),
          ChangeNotifierProvider<FamilyChallengeProvider>(
            create: (_) => FamilyChallengeProvider(),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('ar', 'SA'),
          supportedLocales: const [Locale('ar', 'SA')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: IslamicTheme.getTheme('emerald_gold'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const GameJourneyScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 240));
  }

  for (final size in [const Size(320, 640), const Size(390, 844)]) {
    testWidgets('Journey screen fits mobile viewport $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final journey = GameJourneyProvider();
      await journey.init();

      await pumpJourney(tester, journey, scale: 1.12);

      expect(find.text('رحلة ألعاب الفردوس'), findsOneWidget);
      expect(find.text('محطات الرحلة'), findsOneWidget);
      expect(find.text('تحديات الأسبوع'), findsOneWidget);
      expect(find.text(journey.weeklyQuests[1].title), findsOneWidget);
      expect(find.textContaining('تُحفظ محلياً'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      journey.dispose();
    });
  }

  testWidgets('Journey screen wraps content at large text scale',
      (tester) async {
    const size = Size(320, 640);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final journey = GameJourneyProvider();
    await journey.init();

    await pumpJourney(tester, journey, scale: 1.6);

    expect(find.text('رحلة ألعاب الفردوس'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    journey.dispose();
  });
}
