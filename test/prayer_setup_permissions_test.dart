import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/prayer_setup_screen.dart';
import 'package:islamic_prayer_app/services/location_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('ar'));

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'explains optional permissions and lets the user choose a city manually',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var locationAttempts = 0;
      final settings = SettingsProvider(
        locationDetector: () async {
          locationAttempts++;
          return const DetectedLocationResult(
            succeeded: false,
            cityArabic: '',
            countryArabic: '',
            displayName: '',
            sourceLabel: 'تعذر التحديد',
          );
        },
      );
      await settings.init();

      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsProvider>.value(
          value: settings,
          child: const MaterialApp(home: PrayerSetupScreen()),
        ),
      );
      await tester.pump();

      expect(locationAttempts, 0);
      expect(
        find.textContaining('رفض إذن الموقع لا يمنع استخدام التطبيق'),
        findsOneWidget,
      );
      expect(find.textContaining('يمكنك تجربة GPS مجددًا'), findsOneWidget);
      expect(
        find.textContaining('لن نطلب إذنها أثناء الإعداد الأولي'),
        findsOneWidget,
      );

      final manualButton = find.text('اختيار مدينة يدويًا');
      expect(manualButton, findsOneWidget);
      await tester.ensureVisible(manualButton);
      await tester.tap(manualButton);
      await tester.pumpAndSettle();

      expect(find.text('اختيار المدينة'), findsOneWidget);
      final city = LocationService.presetCities.first;
      final cityOption = find.text(city.name).first;
      await tester.tap(cityOption);
      await tester.pumpAndSettle();

      expect(settings.hasConfirmedLocation, isTrue);
      expect(settings.cityName, city.name);
      expect(locationAttempts, 0);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      settings.dispose();
    },
  );

  testWidgets('a denied location attempt can be retried without blocking setup',
      (WidgetTester tester) async {
    var locationAttempts = 0;
    final settings = SettingsProvider(
      locationDetector: () async {
        locationAttempts++;
        if (locationAttempts == 1) {
          return const DetectedLocationResult(
            succeeded: false,
            cityArabic: '',
            countryArabic: '',
            displayName: '',
            sourceLabel: 'GPS مرفوض',
            errorMessage: 'لم يُسمح بإذن الموقع',
          );
        }
        return const DetectedLocationResult(
          succeeded: true,
          latitude: 51.5074,
          longitude: -0.1278,
          cityArabic: 'لندن',
          countryArabic: 'بريطانيا',
          displayName: 'لندن، بريطانيا',
          sourceLabel: 'GPS',
          timeZoneId: 'Europe/London',
        );
      },
    );
    await settings.init();

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: const MaterialApp(home: PrayerSetupScreen()),
      ),
    );
    await tester.pump();

    final gpsButton = find.text('استخدم GPS فقط');
    await tester.ensureVisible(gpsButton);
    await tester.tap(gpsButton);
    await tester.pumpAndSettle();

    expect(locationAttempts, 1);
    expect(settings.hasConfirmedLocation, isFalse);
    expect(find.text('لم يُسمح بإذن الموقع'), findsOneWidget);
    expect(find.text('اختيار مدينة يدويًا'), findsOneWidget);
    expect(find.text('المتابعة لاحقًا دون ضبط الآن'), findsOneWidget);

    await tester.ensureVisible(gpsButton);
    await tester.tap(gpsButton);
    await tester.pumpAndSettle();

    expect(locationAttempts, 2);
    expect(settings.hasConfirmedLocation, isTrue);
    expect(settings.cityName, 'لندن، بريطانيا');
    expect(find.text('تم تحديد موقعك: لندن، بريطانيا'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    settings.dispose();
  });
}
