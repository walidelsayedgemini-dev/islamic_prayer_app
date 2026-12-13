import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/widgets/prayer_location_status.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('default settings show provisional-times notice and city action',
      (tester) async {
    final settings = SettingsProvider();
    var chooseCityCalls = 0;

    await tester.pumpWidget(
      _app(
        PrayerLocationStatus(
          settings: settings,
          onChooseCity: () => chooseCityCalls++,
        ),
      ),
    );

    expect(find.text('المواقيت مؤقتة حتى اختيار المدينة'), findsOneWidget);
    expect(find.text('اختيار المدينة'), findsOneWidget);
    await tester.tap(find.text('اختيار المدينة'));
    expect(chooseCityCalls, 1);
    expect(tester.takeException(), isNull);
    settings.dispose();
  });

  testWidgets('manual confirmation hides the notice reactively',
      (tester) async {
    final settings = SettingsProvider();
    await settings.init();

    await tester.pumpWidget(_app(
      PrayerLocationStatus(
        settings: settings,
        onChooseCity: () {},
      ),
    ));
    expect(find.text('المواقيت مؤقتة حتى اختيار المدينة'), findsOneWidget);

    settings.setManualLocation(21.4225, 39.8262, 'مكة المكرمة، السعودية');
    await tester.pump();

    expect(find.text('المواقيت مؤقتة حتى اختيار المدينة'), findsNothing);
    expect(find.text('اختيار المدينة'), findsNothing);
    expect(tester.takeException(), isNull);
    settings.dispose();
  });

  testWidgets('confirmed GPS and network source labels hide the notice',
      (tester) async {
    for (final source in <String>['GPS الدقيق', 'الشبكة (احتياطي)']) {
      final settings = await _settingsWithLocation(source: source);
      await tester.pumpWidget(_app(
        PrayerLocationStatus(
          settings: settings,
          onChooseCity: () {},
        ),
      ));
      expect(find.text('المواقيت مؤقتة حتى اختيار المدينة'), findsNothing);
      expect(find.text('اختيار المدينة'), findsNothing);
      expect(tester.takeException(), isNull);
      settings.dispose();
    }
  });

  testWidgets(
      'provisional source stays visible even when stale fields claim confirmation',
      (tester) async {
    final settings = await _settingsWithLocation(
      source: 'إحداثيات مؤقتة غير مؤكدة',
    );

    await tester.pumpWidget(_app(
      PrayerLocationStatus(
        settings: settings,
        onChooseCity: () {},
      ),
    ));

    expect(settings.hasConfirmedLocation, isFalse);
    expect(find.text('المواقيت مؤقتة حتى اختيار المدينة'), findsOneWidget);
    expect(find.text('اختيار المدينة'), findsOneWidget);
    settings.dispose();
  });

  testWidgets('Arabic RTL card remains usable at 320px with 2x text',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final settings = SettingsProvider();

    await tester.pumpWidget(
      _app(
        PrayerLocationStatus(
          settings: settings,
          onChooseCity: () {},
        ),
        textScale: 2,
      ),
    );

    expect(find.text('المواقيت مؤقتة حتى اختيار المدينة'), findsOneWidget);
    expect(find.text('اختيار المدينة'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('اختيار المدينة'))),
        TextDirection.rtl);
    expect(tester.getSize(find.text('اختيار المدينة')).height, greaterThan(0));
    expect(tester.takeException(), isNull);
    settings.dispose();
  });

  test('explicit unconfirmed location remains unconfirmed on restart',
      () async {
    SharedPreferences.setMockInitialValues({
      'lat': 21.4225,
      'lng': 39.8262,
      'city_name': 'مكة المكرمة، السعودية',
      'location_source': 'اختيار يدوي من قائمة المدن',
      'location_confirmed': false,
      'auto_loc': false,
    });
    final settings = SettingsProvider();
    await settings.init();
    expect(settings.hasConfirmedLocation, isFalse);
    settings.dispose();
  });

  test('valid legacy manual city still migrates without a confirmation flag',
      () async {
    SharedPreferences.setMockInitialValues({
      'lat': 21.4225,
      'lng': 39.8262,
      'city_name': 'مكة المكرمة، السعودية',
      'auto_loc': false,
    });
    final settings = SettingsProvider();
    await settings.init();
    expect(settings.hasConfirmedLocation, isTrue);
    settings.dispose();
  });
}

Widget _app(Widget child, {double textScale = 1}) {
  return MaterialApp(
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B5B)),
      useMaterial3: true,
    ),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          body: Padding(padding: const EdgeInsets.all(12), child: child)),
    ),
  );
}

Future<SettingsProvider> _settingsWithLocation({required String source}) async {
  SharedPreferences.setMockInitialValues({
    'lat': 21.4225,
    'lng': 39.8262,
    'city_name': 'مكة المكرمة، السعودية',
    'auto_loc': false,
    'location_source': source,
    'location_confirmed': true,
  });
  final settings = SettingsProvider();
  await settings.init();
  return settings;
}
