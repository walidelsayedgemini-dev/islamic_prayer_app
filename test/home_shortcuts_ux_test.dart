import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/prayer_home_screen.dart';
import 'package:islamic_prayer_app/services/home_shortcuts_store.dart';
import 'package:islamic_prayer_app/theme/islamic_theme.dart';

Finder _sheetCheckbox(String title) => find.ancestor(
      of: find.descendant(
          of: find.byType(ListView), matching: find.text(title)),
      matching: find.byType(CheckboxListTile),
    );

Future<void> _revealCheckbox(WidgetTester tester, String title) async {
  await tester.scrollUntilVisible(_sheetCheckbox(title), 120,
      scrollable: find
          .descendant(
              of: find.byType(ListView), matching: find.byType(Scrollable))
          .last);
  await tester.pump();
}

Future<void> _openCustomization(WidgetTester tester) async {
  await tester.ensureVisible(find.text('تخصيص'));
  await tester.tap(find.text('تخصيص'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _saveCustomization(WidgetTester tester) async {
  await tester.ensureVisible(find.text('حفظ الاختيارات'));
  await tester.tap(find.text('حفظ الاختيارات'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => initializeDateFormatting('ar'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('home shortcut storage keeps valid order and caps selections at four',
      () async {
    expect(await HomeShortcutsStore.load(), isNull);
    expect(
        await HomeShortcutsStore.save([
          HomeShortcutsStore.arenaId,
          HomeShortcutsStore.quranId,
          HomeShortcutsStore.qiblaId,
          HomeShortcutsStore.calendarId,
          HomeShortcutsStore.gameJourneyId,
          'unknown',
          HomeShortcutsStore.arenaId,
        ]),
        isTrue);
    expect(await HomeShortcutsStore.load(), <String>[
      HomeShortcutsStore.arenaId,
      HomeShortcutsStore.quranId,
      HomeShortcutsStore.qiblaId,
      HomeShortcutsStore.calendarId,
    ]);
  });

  testWidgets('customization, more/less, and reopen work in narrow RTL UI',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_wrapHome(scale: 1.15));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.ensureVisible(find.text('مسارات أخرى لليوم'));
    expect(find.text('القرآن الكريم'), findsOneWidget);
    expect(find.text('أذكار المسلم'), findsOneWidget);
    expect(find.text('اتجاه القبلة'), findsOneWidget);
    expect(find.text('رحلتي'), findsOneWidget);
    expect(find.text('صالة الألعاب'), findsNothing);
    await tester.ensureVisible(find.text('عرض المزيد'));
    await tester.tap(find.text('عرض المزيد'));
    await tester.pump();
    expect(find.text('التقويم'), findsOneWidget);
    expect(find.text('صالة الألعاب'), findsOneWidget);
    expect(find.text('رحلة الألعاب'), findsOneWidget);
    await tester.ensureVisible(find.text('عرض أقل'));
    await tester.tap(find.text('عرض أقل'));
    await tester.pump();

    await _openCustomization(tester);
    expect(find.text('تخصيص الاختصارات'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('تخصيص الاختصارات'))),
        TextDirection.rtl);
    // ListView builds only visible entries; reveal each target by scrolling.
    await _revealCheckbox(tester, 'أذكار المسلم');
    await tester.tap(_sheetCheckbox('أذكار المسلم'));
    await tester.pump();
    await _revealCheckbox(tester, 'التقويم');
    await tester.tap(_sheetCheckbox('التقويم'));
    await tester.pump();
    await _saveCustomization(tester);
    expect(find.text('أذكار المسلم'), findsNothing);
    expect(find.text('التقويم'), findsOneWidget);
    expect(await HomeShortcutsStore.load(),
        ['quran', 'qibla', 'journey', 'calendar']);

    await _openCustomization(tester);
    await _revealCheckbox(tester, 'أذكار المسلم');
    expect(
        tester.widget<CheckboxListTile>(_sheetCheckbox('أذكار المسلم')).value,
        isFalse);
    await _revealCheckbox(tester, 'التقويم');
    expect(tester.widget<CheckboxListTile>(_sheetCheckbox('التقويم')).value,
        isTrue);
    await _saveCustomization(tester);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_wrapHome(scale: 1.15));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('أذكار المسلم'), findsNothing);
    expect(find.text('التقويم'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Widget _wrapHome({double scale = 1}) => ChangeNotifierProvider(
      create: (_) => SettingsProvider(),
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: IslamicTheme.getTheme('emerald_gold'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const PrayerHomeScreen(),
      ),
    );
