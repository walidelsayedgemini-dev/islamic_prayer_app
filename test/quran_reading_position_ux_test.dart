import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_prayer_app/models/quran_model.dart';
import 'package:islamic_prayer_app/providers/audio_player_provider.dart';
import 'package:islamic_prayer_app/providers/firdaws_user_provider.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/quran_reader_screen.dart';
import 'package:islamic_prayer_app/services/activity_stats_store.dart';

Widget _app() => MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => AudioPlayerProvider()),
        ChangeNotifierProvider(create: (_) => FirdawsUserProvider()),
      ],
      child: const MaterialApp(
        home: QuranReaderScreen(initialSurahNumber: 1),
      ),
    );

Future<void> _load(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(800, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.runAsync(QuranRepository.loadCompleteQuran);
  await tester.pumpWidget(_app());
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 300));
    if (find
            .byTooltip('حفظ موضع القراءة عند هذه الآية')
            .evaluate()
            .isNotEmpty ||
        find.text('حفظ الموضع').evaluate().isNotEmpty) {
      return;
    }
  }
  fail('Quran reader did not load');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('ordinary surah navigation preserves saved reading position',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'quran_last_surah': 18,
      'quran_last_ayah': 10,
      'quran_mushaf_mode': true,
    });
    await _load(tester);
    final next = find.textContaining('السورة التالية:');
    await tester.scrollUntilVisible(next, 400,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(next);
    await tester.pump(const Duration(milliseconds: 400));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('quran_last_surah'), 18);
    expect(prefs.getInt('quran_last_ayah'), 10);
    expect(await QuranWirdStore.loadToday(), isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final pageMode in [false, true]) {
    testWidgets('explicit ${pageMode ? 'page' : 'ayah'} save counts wird once',
        (tester) async {
      SharedPreferences.setMockInitialValues({'quran_mushaf_mode': pageMode});
      await _load(tester);
      final save = pageMode
          ? find.text('حفظ الموضع').first
          : find.byTooltip('حفظ موضع القراءة عند هذه الآية').first;
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pump(const Duration(milliseconds: 350));
      expect(await QuranWirdStore.loadToday(), {1});
      await tester.tap(save);
      await tester.pump(const Duration(milliseconds: 350));
      expect(await QuranWirdStore.loadToday(), {1});
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('quran_last_surah'), 1);
      expect(prefs.getInt('quran_last_ayah'), 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
