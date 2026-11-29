import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_prayer_app/models/quran_khatma_plan.dart';
import 'package:islamic_prayer_app/models/quran_model.dart';
import 'package:islamic_prayer_app/providers/audio_player_provider.dart';
import 'package:islamic_prayer_app/providers/firdaws_user_provider.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/quran_reader_screen.dart';
import 'package:islamic_prayer_app/services/quran_khatma_store.dart';

Widget _readerApp({int? initialSurahNumber}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<SettingsProvider>(
          create: (_) => SettingsProvider()),
      ChangeNotifierProvider<AudioPlayerProvider>(
          create: (_) => AudioPlayerProvider()),
      ChangeNotifierProvider<FirdawsUserProvider>(
          create: (_) => FirdawsUserProvider()),
    ],
    child: MaterialApp(
      home: QuranReaderScreen(initialSurahNumber: initialSurahNumber),
    ),
  );
}

Future<void> _loadQuranDataForTest(WidgetTester tester) async {
  await tester.runAsync(() => QuranRepository.loadCompleteQuran());
}

Future<void> _pumpReader(WidgetTester tester) async {
  await _loadQuranDataForTest(tester);
  await tester.pumpWidget(_readerApp());
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 350));
    if (find.text('ابدأ خطة ختمة جديدة').evaluate().isNotEmpty ||
        find.text('حفظ الموضع').evaluate().isNotEmpty ||
        find.text('تعذّر فتح المصحف').evaluate().isNotEmpty) {
      break;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('user can create a new plan from the Quran index',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _pumpReader(tester);
    expect(find.text('خطة ختمة اختيارية'), findsOneWidget);
    expect(find.text('ابدأ خطة ختمة جديدة'), findsOneWidget);

    await tester.tap(find.text('ابدأ خطة ختمة جديدة'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('خطة ختمة جديدة'), findsOneWidget);
    expect(find.text('هدف صفحات يومي'), findsOneWidget);
    await tester.tap(find.text('ابدأ الآن'));
    await tester.pump(const Duration(milliseconds: 350));

    final plan = await QuranKhatmaStore.load();
    expect(plan, isNotNull);
    expect(plan!.completedPages, isEmpty);
    expect(plan.targetType, QuranKhatmaTargetType.dailyPages);
    expect(find.textContaining('٠ من ٦٠٤ صفحة فريدة'), findsOneWidget);
    expect(find.text('تذكير يومي بالختمة'), findsOneWidget);
    expect(find.text('اختياري، بإشعار صامت وفي الوقت الذي تختاره.'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening and bookmarking do not count; explicit save does',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({'quran_mushaf_mode': false});
    await _loadQuranDataForTest(tester);
    await QuranKhatmaStore.startNew(
      targetType: QuranKhatmaTargetType.dailyPages,
      targetValue: 4,
    );
    await tester.pumpWidget(_readerApp(initialSurahNumber: 1));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 300));
      if (find.byTooltip('إضافة علامة مرجعية').evaluate().isNotEmpty) break;
    }
    expect((await QuranKhatmaStore.load())!.completedPages, isEmpty);

    final star = find.byTooltip('إضافة علامة مرجعية').first;
    await tester.tap(star);
    await tester.pump(const Duration(milliseconds: 200));
    expect((await QuranKhatmaStore.load())!.completedPages, isEmpty);

    final readingPosition =
        find.byTooltip('حفظ موضع القراءة عند هذه الآية').first;
    await tester.tap(readingPosition);
    await tester.pump(const Duration(milliseconds: 200));
    expect((await QuranKhatmaStore.load())!.completedPages, isEmpty);

    await tester.tap(find.byTooltip('عرض صفحات المصحف'));
    await tester.pump(const Duration(milliseconds: 300));
    final manualRecord = find.text('حفظ الموضع');
    expect(manualRecord, findsOneWidget);
    await tester.tap(manualRecord);
    await tester.pump(const Duration(milliseconds: 350));
    expect((await QuranKhatmaStore.load())!.completedPages, {1});
    expect(tester.takeException(), isNull);
  });

  testWidgets('automatic recording preference is off until user confirms',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _pumpReader(tester);
    await tester.tap(find.text('ابدأ خطة ختمة جديدة'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('ابدأ الآن'));
    await tester.pump(const Duration(milliseconds: 350));

    final option = find.text('احتساب الصفحة عند حفظ موضع الآية');
    expect(option, findsOneWidget);
    expect(await QuranKhatmaStore.autoRecordOnSaveEnabled(), isFalse);
    await tester.tap(option);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('تأكيد التسجيل التلقائي'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(await QuranKhatmaStore.autoRecordOnSaveEnabled(), isFalse);

    await tester.tap(option);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('تفعيل التسجيل'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(await QuranKhatmaStore.autoRecordOnSaveEnabled(), isTrue);
  });

  testWidgets('with auto-record enabled only explicit verse save counts once',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({'quran_mushaf_mode': false});
    await _loadQuranDataForTest(tester);
    await QuranKhatmaStore.startNew(
      targetType: QuranKhatmaTargetType.dailyPages,
      targetValue: 4,
    );
    await QuranKhatmaStore.setAutoRecordOnSaveEnabled(true);
    await tester.pumpWidget(_readerApp(initialSurahNumber: 1));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 300));
      if (find
          .byTooltip('حفظ موضع القراءة عند هذه الآية')
          .evaluate()
          .isNotEmpty) {
        break;
      }
    }

    expect((await QuranKhatmaStore.load())!.completedPages, isEmpty);
    await tester.tap(find.byTooltip('إضافة علامة مرجعية').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect((await QuranKhatmaStore.load())!.completedPages, isEmpty);

    final savePosition = find.byTooltip('حفظ موضع القراءة عند هذه الآية').first;
    await tester.tap(savePosition);
    await tester.pump(const Duration(milliseconds: 350));
    expect((await QuranKhatmaStore.load())!.completedPages, {1});
    await tester.tap(savePosition);
    await tester.pump(const Duration(milliseconds: 350));
    expect((await QuranKhatmaStore.load())!.completedPages, {1});
    expect(tester.takeException(), isNull);
  });
}
