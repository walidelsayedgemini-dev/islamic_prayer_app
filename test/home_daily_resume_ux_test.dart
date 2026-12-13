import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/models/quran_model.dart';
import 'package:islamic_prayer_app/providers/audio_player_provider.dart';
import 'package:islamic_prayer_app/providers/firdaws_user_provider.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/prayer_home_screen.dart';
import 'package:islamic_prayer_app/screens/quran_reader_screen.dart';
import 'package:islamic_prayer_app/theme/islamic_theme.dart';

Widget _homeHarness({double textScale = 1}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<SettingsProvider>(
        create: (_) => SettingsProvider(),
      ),
      ChangeNotifierProvider<AudioPlayerProvider>(
        create: (_) => AudioPlayerProvider(),
      ),
      ChangeNotifierProvider<FirdawsUserProvider>(
        create: (_) => FirdawsUserProvider(),
      ),
    ],
    child: MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: IslamicTheme.getTheme('emerald_gold', isNight: false),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        ),
      ),
      home: const PrayerHomeScreen(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('home preserves RTL and readable narrow/large layouts',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_homeHarness(textScale: 1.35));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('مسارات أخرى لليوم'), findsOneWidget);
    expect(find.text('الصلاة القادمة'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.binding.setSurfaceSize(const Size(1100, 800));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('مواقيت الصلاة اليوم'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid or absent saved position does not show resume card',
      (tester) async {
    await tester.pumpWidget(_homeHarness());
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.text('كمّل من حيث توقفت'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved position opens QuranReaderScreen and keeps its reference',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'quran_last_surah': 2,
      'quran_last_ayah': 255,
      'quran_mushaf_mode': false,
    });
    await tester.runAsync(QuranRepository.loadCompleteQuran);
    await tester.pumpWidget(_homeHarness());
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();

    final resume = find.text('كمّل من حيث توقفت');
    expect(resume, findsOneWidget);
    expect(find.text('سورة البقرة · الآية ٢٥٥'), findsOneWidget);
    expect(find.textContaining('الآية ٢٥٥'), findsOneWidget);

    await tester.ensureVisible(resume);
    await tester.tap(resume);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.byType(QuranReaderScreen), findsOneWidget);
    for (var i = 0; i < 18; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    final target = find.text('الآية ٢٥٥');
    expect(target, findsOneWidget);
    expect(tester.getTopLeft(target).dy, inInclusiveRange(0, 600));

    await tester.tap(find.byTooltip('العودة إلى فهرس السور'));
    await tester.pump();
    await tester.tap(find.byTooltip('إغلاق المصحف'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('كمّل من حيث توقفت'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('quran_last_surah'), 2);
    expect(prefs.getInt('quran_last_ayah'), 255);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
