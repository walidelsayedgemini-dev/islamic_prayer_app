import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_prayer_app/models/quran_model.dart';
import 'package:islamic_prayer_app/models/quran_reading_preferences.dart';
import 'package:islamic_prayer_app/providers/audio_player_provider.dart';
import 'package:islamic_prayer_app/providers/firdaws_user_provider.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/quran_reader_screen.dart';
import 'package:islamic_prayer_app/services/activity_stats_store.dart';
import 'package:islamic_prayer_app/services/quran_reading_preferences_store.dart';

Widget _app({
  MediaQueryData? mediaQuery,
}) {
  final child = MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => SettingsProvider()),
      ChangeNotifierProvider(create: (_) => AudioPlayerProvider()),
      ChangeNotifierProvider(create: (_) => FirdawsUserProvider()),
    ],
    child: const MaterialApp(
      home: QuranReaderScreen(initialSurahNumber: 1),
    ),
  );
  if (mediaQuery == null) return child;
  return MediaQuery(data: mediaQuery, child: child);
}

Future<void> _loadReader(
  WidgetTester tester, {
  bool pageMode = false,
  MediaQueryData? mediaQuery,
}) async {
  await tester.binding.setSurfaceSize(
    mediaQuery?.size ?? const Size(800, 1400),
  );
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.runAsync(QuranRepository.loadCompleteQuran);
  SharedPreferences.setMockInitialValues({
    'quran_mushaf_mode': pageMode,
  });
  await tester.pumpWidget(_app(
    mediaQuery: mediaQuery,
  ));
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 300));
    if (find.byType(QuranReaderScreen).evaluate().isNotEmpty &&
        (find.text('أدوات القراءة').evaluate().isNotEmpty ||
            find.text('حفظ الموضع').evaluate().isNotEmpty)) {
      return;
    }
  }
  fail('Quran reader did not load');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Quran reading preferences', () {
    test('malformed and out-of-range values recover to validated bounds',
        () async {
      SharedPreferences.setMockInitialValues({
        QuranReadingPreferencesStore.fontSizeKey: 'not-a-number',
        QuranReadingPreferencesStore.lineSpacingKey: 999.0,
      });
      final loaded = await QuranReadingPreferencesStore.load();
      expect(loaded.fontSize, QuranReadingPreferences.defaultFontSize);
      expect(loaded.lineSpacing, QuranReadingPreferences.maxLineSpacing);

      await QuranReadingPreferencesStore.save(const QuranReadingPreferences(
        fontSize: 2,
        lineSpacing: double.nan,
      ));
      final saved = await SharedPreferences.getInstance();
      expect(saved.getDouble(QuranReadingPreferencesStore.fontSizeKey),
          QuranReadingPreferences.minFontSize);
      expect(saved.getDouble(QuranReadingPreferencesStore.lineSpacingKey),
          QuranReadingPreferences.defaultLineSpacing);
      expect(
          QuranReadingPreferencesStore.backupKeys,
          containsAll(<String>[
            QuranReadingPreferencesStore.fontSizeKey,
            QuranReadingPreferencesStore.lineSpacingKey,
          ]));
    });
  });

  testWidgets('long press opens actions without implicit save or progress',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'quran_mushaf_mode': false,
    });
    await _loadReader(tester);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('مساعدة القارئ'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('quran_last_surah'), isNull);
    expect(await QuranWirdStore.loadToday(), isEmpty);

    final ayah = find.textContaining('﴿١﴾').first;
    await tester.ensureVisible(ayah);
    await tester.longPress(ayah);
    await tester.pump(const Duration(milliseconds: 300));

    expect(
        find.byKey(const ValueKey('quran_ayah_quick_actions')), findsOneWidget);
    expect(find.byKey(const ValueKey('quran_quick_copy')), findsOneWidget);
    expect(find.byKey(const ValueKey('quran_quick_save_position')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('quran_quick_tafsir')), findsOneWidget);
    expect(find.byKey(const ValueKey('quran_quick_listen')), findsOneWidget);
    expect(prefs.getInt('quran_last_surah'), isNull);
    expect(await QuranWirdStore.loadToday(), isEmpty);

    await tester.tap(find.byKey(const ValueKey('quran_quick_save_position')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(prefs.getInt('quran_last_surah'), 1);
    expect(await QuranWirdStore.loadToday(), {1});
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'reading settings preview cancels, applies, and reopens persisted values',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'quran_mushaf_mode': false,
    });
    await _loadReader(tester);
    final prefs = await SharedPreferences.getInstance();
    await tester
        .tap(find.byKey(const ValueKey('quran_reading_settings_button')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const ValueKey('quran_reading_settings_preview')),
        findsOneWidget);
    expect(find.text('حجم الخط: 23'), findsOneWidget);

    final firstFontSlider = tester.widget<Slider>(
      find.byKey(const ValueKey('quran_reading_font_slider')),
    );
    firstFontSlider.onChanged!(30);
    await tester.pump();
    expect(find.text('حجم الخط: 23'), findsNothing);
    tester
        .widget<OutlinedButton>(
            find.byKey(const ValueKey('quran_reading_settings_cancel')))
        .onPressed!();
    await tester.pump(const Duration(milliseconds: 250));
    expect(prefs.getDouble(QuranReadingPreferencesStore.fontSizeKey), isNull);

    await tester
        .tap(find.byKey(const ValueKey('quran_reading_settings_button')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('حجم الخط: 23'), findsOneWidget);
    final secondFontSlider = tester.widget<Slider>(
      find.byKey(const ValueKey('quran_reading_font_slider')),
    );
    secondFontSlider.onChanged!(30);
    final spacingSlider = tester.widget<Slider>(
      find.byKey(const ValueKey('quran_reading_spacing_slider')),
    );
    spacingSlider.onChanged!(1.6);
    await tester.pump();
    tester
        .widget<FilledButton>(
            find.byKey(const ValueKey('quran_reading_settings_apply')))
        .onPressed!();
    await tester.pump(const Duration(milliseconds: 400));
    expect(prefs.getDouble(QuranReadingPreferencesStore.fontSizeKey),
        isNot(QuranReadingPreferences.defaultFontSize));
    expect(prefs.getDouble(QuranReadingPreferencesStore.lineSpacingKey),
        isNotNull);

    await tester
        .tap(find.byKey(const ValueKey('quran_reading_settings_button')));
    await tester.pump(const Duration(milliseconds: 250));
    final reopenedSlider = tester.widget<Slider>(
      find.byKey(const ValueKey('quran_reading_font_slider')),
    );
    expect(
        reopenedSlider.value,
        closeTo(
            prefs.getDouble(QuranReadingPreferencesStore.fontSizeKey)!, .1));
    tester
        .widget<OutlinedButton>(
            find.byKey(const ValueKey('quran_reading_settings_cancel')))
        .onPressed!();
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('page view remains safe at narrow width and large text',
      (tester) async {
    await _loadReader(
      tester,
      pageMode: true,
      mediaQuery: const MediaQueryData(
        size: Size(320, 900),
        textScaler: TextScaler.linear(1.8),
      ),
    );
    expect(find.text('أدوات القراءة'), findsOneWidget);
    expect(find.byType(Scrollable), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
