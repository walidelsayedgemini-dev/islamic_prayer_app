import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_prayer_app/providers/firdaws_user_provider.dart';
import 'package:islamic_prayer_app/screens/prayer_stats_screen.dart';
import 'package:islamic_prayer_app/theme/islamic_theme.dart';

Future<Widget> _testApp({required bool dark, required double textScale}) async {
  final user = FirdawsUserProvider();
  await user.init();

  return ChangeNotifierProvider<FirdawsUserProvider>.value(
    value: user,
    child: MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: IslamicTheme.getTheme('emerald_gold', isNight: dark),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      home: const PrayerStatsScreen(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final dark in [false, true]) {
    for (final textScale in [1.5, 2.0]) {
      testWidgets(
        'stats fit 320px RTL layout at ${textScale}x text in '
        '${dark ? 'dark' : 'light'} theme',
        (tester) async {
          await tester.binding.setSurfaceSize(const Size(320, 640));
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            await _testApp(dark: dark, textScale: textScale),
          );
          await tester.pump(const Duration(milliseconds: 120));

          expect(find.byType(PrayerStatsScreen), findsOneWidget);
          expect(find.text('آخر 30 يومًا'), findsNWidgets(2));
          expect(find.text('الشهر كاملًا'), findsNothing);
          expect(
              find.textContaining('كل مربع يمثل يومًا واحدًا'), findsOneWidget);
          expect(find.byType(Wrap), findsWidgets);
          expect(tester.takeException(), isNull);

          final today = DateTime.now();
          final todayDate = '${today.day.toString().padLeft(2, '0')}/'
              '${today.month.toString().padLeft(2, '0')}/${today.year}';
          final hasFullDateTooltip = tester
              .widgetList<Tooltip>(find.byType(Tooltip))
              .any((tooltip) =>
                  (tooltip.message ?? '').contains(todayDate) &&
                  (tooltip.message ?? '').contains('المكتمل'));
          expect(hasFullDateTooltip, isTrue);

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        },
      );
    }
  }
}
