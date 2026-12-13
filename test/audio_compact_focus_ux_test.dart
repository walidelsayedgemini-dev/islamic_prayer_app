import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_prayer_app/models/quran_model.dart';
import 'package:islamic_prayer_app/providers/audio_player_provider.dart';
import 'package:islamic_prayer_app/providers/firdaws_user_provider.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/quran_reader_screen.dart';
import 'package:islamic_prayer_app/theme/islamic_theme.dart';
import 'package:islamic_prayer_app/widgets/persistent_audio_player_bar.dart';

// UI tests exercise dispatch and visible state, not native audio plugins/network.
class _UiAudioPlayer extends AudioPlayerProvider {
  bool loaded = false;
  bool playing = false;
  int toggleCalls = 0;
  @override
  Future<void> refreshDownloadedKeys() async {}
  @override
  bool get isPlaying => playing;
  @override
  bool get isLoading => false;
  @override
  String? get currentAudioId => loaded ? 'surah_1' : null;
  @override
  int? get currentSurahNumber => loaded ? 1 : null;
  @override
  bool get supportsOfflineDownload => false;
  @override
  Future<void> playSurahByNumber(int number) async {
    loaded = true;
    playing = true;
    notifyListeners();
  }

  @override
  Future<void> togglePlay() async {
    toggleCalls++;
    playing = !playing;
    notifyListeners();
  }
}

Widget _audioApp(AudioPlayerProvider player, {double textScale = 1}) {
  return ChangeNotifierProvider.value(
    value: player,
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: PersistentAudioPlayerBar(
            themeOption: IslamicTheme.getThemeOption('desert_night'),
            onOpenDrawer: () {},
          ),
        ),
      ),
    ),
  );
}

Widget _readerApp(AudioPlayerProvider player, {int? initialAyahNumber}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => SettingsProvider()),
      ChangeNotifierProvider.value(value: player),
      ChangeNotifierProvider(create: (_) => FirdawsUserProvider()),
    ],
    child: MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: QuranReaderScreen(
            initialSurahNumber: 1, initialAyahNumber: initialAyahNumber),
      ),
    ),
  );
}

Future<void> _transition(WidgetTester tester) async {
  // The playing equalizer intentionally animates continuously; bounded pumps
  // finish modal transitions without pumpAndSettle waiting for that animation.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

Future<void> _pumpReader(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 250));
    if (find.text('أدوات القراءة').evaluate().isNotEmpty ||
        find.text('وضع التركيز').evaluate().isNotEmpty) {
      return;
    }
  }
  fail('Quran reader did not load');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('compact audio bar opens, closes, and keeps detail controls',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final player = _UiAudioPlayer();
    addTearDown(player.dispose);
    await player.playSurahByNumber(1);
    await tester.pumpWidget(_audioApp(player, textScale: 1.8));
    await tester.pump();
    expect(find.byTooltip('فتح تفاصيل الصوت'), findsOneWidget);
    expect(find.byTooltip('رجوع 10 ثوانٍ'), findsNothing);
    expect(find.text('القارئ:'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('مشغل الصوت المصغر')), findsOneWidget);
    await tester.tap(find.byTooltip('فتح تفاصيل الصوت'));
    await _transition(tester);
    expect(find.text('تفاصيل الصوت'), findsOneWidget);
    expect(find.byTooltip('رجوع 10 ثوانٍ'), findsOneWidget);
    expect(find.byTooltip('تقديم 10 ثوانٍ'), findsOneWidget);
    expect(find.byTooltip('تغيير القارئ'), findsOneWidget);
    expect(find.text('مركز التنزيلات'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('تقديم 10 ثوانٍ'));
    await tester.tap(find.byTooltip('تقديم 10 ثوانٍ'));
    await tester.pump();
    expect(player.position, const Duration(seconds: 10));
    await tester.tap(find.byTooltip('إغلاق').last);
    await _transition(tester);
    expect(find.text('تفاصيل الصوت'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('title opens details and compact play control is accessible',
      (tester) async {
    final player = _UiAudioPlayer();
    addTearDown(player.dispose);
    await player.playSurahByNumber(1);
    await tester.pumpWidget(_audioApp(player));
    await tester.pump();
    final title = find.bySemanticsLabel(RegExp('فتح تفاصيل الصوت سورة'));
    expect(title, findsOneWidget);
    await tester.tap(title);
    await _transition(tester);
    expect(find.text('تفاصيل الصوت'), findsOneWidget);
    expect(find.byTooltip('إيقاف الصوت مؤقتًا'), findsWidgets);
    await tester.tap(find.byTooltip('إغلاق').last);
    await _transition(tester);
    await tester.tap(find.byTooltip('إيقاف الصوت مؤقتًا'));
    await tester.pump();
    expect(player.toggleCalls, 1);
    expect(find.byTooltip('استئناف الصوت'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('focus mode keeps loaded audio available for pause and resume',
      (tester) async {
    final player = _UiAudioPlayer();
    addTearDown(player.dispose);
    await tester.runAsync(QuranRepository.loadCompleteQuran);
    await player.playSurahByNumber(1);
    await tester.pumpWidget(_readerApp(player));
    await _pumpReader(tester);
    await tester.ensureVisible(find.text('وضع التركيز'));
    await tester.tap(find.text('وضع التركيز'));
    await _transition(tester);
    expect(find.byTooltip('إيقاف التلاوة مؤقتًا'), findsOneWidget);
    expect(find.byType(PersistentAudioPlayerBar), findsNothing);
    await tester.tap(find.byTooltip('إيقاف التلاوة مؤقتًا'));
    await tester.pump();
    expect(player.toggleCalls, 1);
    expect(find.byTooltip('استئناف التلاوة'), findsOneWidget);
    await tester.tap(find.byTooltip('استئناف التلاوة'));
    await tester.pump();
    expect(player.toggleCalls, 2);
    expect(find.byType(SelectableText), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('initial ayah target highlights without changing saved position',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({
      'quran_last_surah': 18,
      'quran_last_ayah': 10,
      'quran_mushaf_mode': false,
    });
    await tester.runAsync(QuranRepository.loadCompleteQuran);
    final player = _UiAudioPlayer();
    addTearDown(player.dispose);
    await tester.pumpWidget(_readerApp(player, initialAyahNumber: 2));
    await _pumpReader(tester);
    await _transition(tester);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('quran_last_surah'), 18);
    expect(prefs.getInt('quran_last_ayah'), 10);
    expect(find.text('الآية ٢'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
