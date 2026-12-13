import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_prayer_app/models/quran_model.dart';
import 'package:islamic_prayer_app/providers/audio_player_provider.dart';
import 'package:islamic_prayer_app/providers/firdaws_user_provider.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/quran_reader_screen.dart';
import 'package:islamic_prayer_app/services/quran_bookmarks_store.dart';
import 'package:islamic_prayer_app/widgets/persistent_audio_player_bar.dart';

Widget _readerApp({int? initialSurahNumber}) => MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => AudioPlayerProvider()),
        ChangeNotifierProvider(create: (_) => FirdawsUserProvider()),
      ],
      child: MaterialApp(
        home: QuranReaderScreen(initialSurahNumber: initialSurahNumber),
      ),
    );

Future<void> _pumpUntilLoaded(WidgetTester tester,
    {int? initialSurahNumber}) async {
  await tester.binding.setSurfaceSize(const Size(800, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.runAsync(QuranRepository.loadCompleteQuran);
  await tester.pumpWidget(_readerApp(initialSurahNumber: initialSurahNumber));
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 300));
    if (find.text('أدوات القراءة').evaluate().isNotEmpty ||
        find.textContaining('علاماتي المرجعية').evaluate().isNotEmpty) {
      return;
    }
  }
  fail('Quran reader did not load');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('focus mode is persisted, reversible, and keeps Quran content',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'quran_mushaf_mode': false,
      'quran_last_surah': 18,
      'quran_last_ayah': 10,
    });
    await _pumpUntilLoaded(tester, initialSurahNumber: 1);

    await tester.tap(find.text('وضع التركيز'));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byTooltip('الخروج من وضع التركيز'), findsOneWidget);
    expect(find.text('أدوات القراءة'), findsNothing);
    expect(find.byType(PersistentAudioPlayerBar), findsNothing);
    expect(find.byType(SelectableText), findsWidgets);
    final focusedPrefs = await SharedPreferences.getInstance();
    expect(focusedPrefs.getBool('quran_focus_reading_mode'), isTrue);
    expect(focusedPrefs.getInt('quran_last_surah'), 18);
    expect(focusedPrefs.getInt('quran_last_ayah'), 10);

    await tester.tap(find.byTooltip('الخروج من وضع التركيز'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('أدوات القراءة'), findsOneWidget);
    expect(find.text('وضع التركيز'), findsOneWidget);
    expect(find.byType(PersistentAudioPlayerBar), findsOneWidget);
    expect(
        (await SharedPreferences.getInstance())
            .getBool('quran_focus_reading_mode'),
        isFalse);

    await tester.tap(find.text('وضع التركيز'));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.byTooltip('العودة إلى فهرس السور'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byTooltip('الخروج من وضع التركيز'), findsNothing);
    expect(find.text('المصحف الشريف'), findsWidgets);
    expect(focusedPrefs.getBool('quran_focus_reading_mode'), isFalse);
    expect(focusedPrefs.getInt('quran_last_surah'), 18);
    expect(focusedPrefs.getInt('quran_last_ayah'), 10);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'bookmark sheet searches normalized surah and ayah references and resets',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await QuranBookmarksStore.save([
      QuranBookmark(
        surahNumber: 1,
        ayahNumber: 1,
        surahName: 'الفَاتِحَة',
        savedAt: DateTime(2026, 1, 1),
      ),
    ]);
    await _pumpUntilLoaded(tester);

    final bookmarksButton = find.textContaining('علاماتي المرجعية').first;
    await tester.ensureVisible(bookmarksButton);
    await tester.tap(bookmarksButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final search = find.byKey(const ValueKey('quran_bookmark_search'));
    expect(search, findsOneWidget);
    await tester.enterText(search, 'الفاتحة ١');
    await tester.pump();
    expect(find.textContaining('الآية ١'), findsOneWidget);

    await tester.enterText(search, 'سورة غير موجودة');
    await tester.pump();
    expect(find.text('لا توجد علامات مطابقة'), findsOneWidget);
    expect(find.text('مسح البحث'), findsOneWidget);

    await tester.tap(find.byTooltip('مسح بحث العلامات'));
    await tester.pump();
    expect(find.text('لا توجد علامات مطابقة'), findsNothing);
    expect(find.textContaining('الآية ١'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
