import 'dart:async';

import 'package:adhan/adhan.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/services/location_service.dart';
import 'package:islamic_prayer_app/services/location_clock.dart';
import 'package:islamic_prayer_app/services/notification_capabilities.dart';
import 'package:islamic_prayer_app/services/prayer_reliability_labels.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('ar'));

  group('Location reliability', () {
    test('manual selection supersedes an in-flight lookup and persists',
        () async {
      SharedPreferences.setMockInitialValues({'auto_loc': false});
      final pendingLookup = Completer<DetectedLocationResult>();
      final settings = SettingsProvider(
        locationDetector: () => pendingLookup.future,
      );
      await settings.init();
      expect(settings.canSchedulePrayerAlerts, isFalse);

      final request = settings.refreshCurrentLocation();
      expect(settings.isDetectingLocation, isTrue);

      settings.setManualLocation(21.4225, 39.8262, 'مكة المكرمة، السعودية');
      expect(settings.canSchedulePrayerAlerts, isTrue);
      pendingLookup.complete(
        const DetectedLocationResult(
          succeeded: true,
          latitude: 51.5074,
          longitude: -0.1278,
          cityArabic: 'لندن',
          countryArabic: 'بريطانيا',
          displayName: 'لندن، بريطانيا',
          sourceLabel: 'GPS الدقيق',
        ),
      );

      final staleResult = await request;
      expect(staleResult.succeeded, isFalse);
      expect(settings.cityName, 'مكة المكرمة، السعودية');
      expect(settings.latitude, 21.4225);
      expect(settings.longitude, 39.8262);
      expect(settings.isAutoLocation, isFalse);
      expect(settings.isDetectingLocation, isFalse);
      expect(settings.hasConfirmedLocation, isTrue);
      expect(settings.locationSourceLabel, 'اختيار يدوي من قائمة المدن');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('city_name'), 'مكة المكرمة، السعودية');
      expect(prefs.getDouble('lat'), 21.4225);
      expect(prefs.getDouble('lng'), 39.8262);
      expect(prefs.getBool('auto_loc'), isFalse);
      expect(prefs.getBool('location_confirmed'), isTrue);
      expect(prefs.getString('tz_id'), 'Asia/Riyadh');
      expect(prefs.getString('tz_source'), 'preset');

      final restored = SettingsProvider(
        locationDetector: () async => const DetectedLocationResult(
          succeeded: false,
          cityArabic: '',
          countryArabic: '',
          displayName: '',
          sourceLabel: 'تعذر التحديد',
        ),
      );
      await restored.init();
      expect(restored.canSchedulePrayerAlerts, isTrue);
      expect(restored.cityName, 'مكة المكرمة، السعودية');
      expect(restored.latitude, 21.4225);
      expect(restored.longitude, 39.8262);
      expect(restored.isAutoLocation, isFalse);
      expect(restored.hasConfirmedLocation, isTrue);
      expect(restored.locationSourceLabel, 'اختيار يدوي من قائمة المدن');
      expect(restored.timeZoneId, 'Asia/Riyadh');
      expect(restored.timeZoneSourceLabel, 'المدينة المختارة');
    });

    test('default coordinates are not presented as a confirmed location',
        () async {
      SharedPreferences.setMockInitialValues({'auto_loc': false});
      final settings = SettingsProvider(
        locationDetector: () async => const DetectedLocationResult(
          succeeded: false,
          cityArabic: '',
          countryArabic: '',
          displayName: '',
          sourceLabel: 'تعذر التحديد',
        ),
      );
      await settings.init();

      expect(settings.hasConfirmedLocation, isFalse);
      expect(settings.canSchedulePrayerAlerts, isFalse);
      expect(settings.locationSourceLabel, 'إحداثيات مؤقتة غير مؤكدة');
      expect(settings.cityName, 'لم تُحدّد مدينة بعد');
    });

    test('GPS uses a validated device IANA zone only as a labeled fallback',
        () async {
      const channel = MethodChannel('com.islamic.app/firdaws_native');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final previousTarget = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getDeviceTimeZoneId') return 'America/New_York';
        return true;
      });

      try {
        SharedPreferences.setMockInitialValues({'auto_loc': false});
        final settings = SettingsProvider(
          locationDetector: () async => const DetectedLocationResult(
            succeeded: true,
            latitude: 40.7128,
            longitude: -74.0060,
            cityArabic: 'نيويورك',
            countryArabic: 'أمريكا',
            displayName: 'نيويورك، أمريكا',
            sourceLabel: 'GPS الدقيق',
          ),
        );
        await settings.init();
        final result = await settings.refreshCurrentLocation();
        final prefs = await SharedPreferences.getInstance();

        expect(result.succeeded, isTrue);
        expect(settings.timeZoneId, 'America/New_York');
        expect(
          settings.timeZoneSourceLabel,
          'إعدادات المنطقة الزمنية في الجهاز',
        );
        expect(settings.lastLocationStatus,
            contains('المنطقة الزمنية من إعداد الجهاز'));
        expect(prefs.getString('tz_source'), 'device');
        settings.dispose();
      } finally {
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = previousTarget;
        LocationClock.setZoneId(null);
      }
    });

    test('automatic location rejects coordinates outside WGS84 bounds',
        () async {
      SharedPreferences.setMockInitialValues({'auto_loc': false});
      final settings = SettingsProvider(
        locationDetector: () async => const DetectedLocationResult(
          succeeded: true,
          latitude: 91,
          longitude: 0,
          cityArabic: 'موقع غير صالح',
          countryArabic: '',
          displayName: 'موقع غير صالح',
          sourceLabel: 'GPS الدقيق',
        ),
      );
      await settings.init();

      final result = await settings.refreshCurrentLocation();

      expect(result.succeeded, isFalse);
      expect(settings.hasConfirmedLocation, isFalse);
      expect(settings.canSchedulePrayerAlerts, isFalse);
      expect(settings.lastLocationError, contains('الإحداثيات المستلمة'));
      settings.dispose();
      LocationClock.setZoneId(null);
    });

    test('network fallback runs only after explicit consent', () async {
      SharedPreferences.setMockInitialValues({'auto_loc': false});
      var gpsOnlyCalls = 0;
      var networkCalls = 0;
      const unavailable = DetectedLocationResult(
        succeeded: false,
        cityArabic: '',
        countryArabic: '',
        displayName: '',
        sourceLabel: 'تعذر التحديد',
        errorMessage: 'لم يتوفر GPS',
      );
      final settings = SettingsProvider(
        locationDetector: () async {
          gpsOnlyCalls++;
          return unavailable;
        },
        networkLocationDetector: () async {
          networkCalls++;
          return const DetectedLocationResult(
            succeeded: true,
            latitude: 30.0444,
            longitude: 31.2357,
            cityArabic: 'القاهرة',
            countryArabic: 'مصر',
            displayName: 'القاهرة، مصر',
            sourceLabel: 'الشبكة',
          );
        },
      );
      await settings.init();

      await settings.refreshCurrentLocation();
      expect(gpsOnlyCalls, 1);
      expect(networkCalls, 0);

      await settings.refreshCurrentLocation(allowNetworkFallback: true);
      expect(gpsOnlyCalls, 2);
      expect(networkCalls, 0);

      final networkResult =
          await settings.confirmNetworkLocationConsentAndRefresh();
      final prefs = await SharedPreferences.getInstance();
      expect(networkResult.succeeded, isTrue);
      expect(networkCalls, 1);
      expect(settings.hasNetworkLocationFallbackConsent, isTrue);
      expect(prefs.getBool('network_location_fallback_consent_v1'), isTrue);
      settings.dispose();
    });

    test('a denied location request can recover on the next user attempt',
        () async {
      SharedPreferences.setMockInitialValues({'auto_loc': false});
      var attempts = 0;
      final settings = SettingsProvider(
        locationDetector: () async {
          attempts++;
          if (attempts == 1) {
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
          );
        },
      );
      await settings.init();

      final denied = await settings.refreshCurrentLocation();
      expect(denied.succeeded, isFalse);
      expect(settings.hasConfirmedLocation, isFalse);
      expect(settings.cityName, 'لم تُحدّد مدينة بعد');
      expect(settings.isDetectingLocation, isFalse);

      final recovered = await settings.refreshCurrentLocation();
      expect(recovered.succeeded, isTrue);
      expect(settings.hasConfirmedLocation, isTrue);
      expect(settings.cityName, 'لندن، بريطانيا');
      expect(settings.isDetectingLocation, isFalse);
      expect(settings.canSchedulePrayerAlerts, isTrue);
      settings.dispose();
    });
  });

  group('Prayer and notification reliability labels', () {
    test('prayer method and madhab labels cover configured choices', () {
      expect(
        PrayerReliabilityLabels.method(CalculationMethod.umm_al_qura),
        'أم القرى',
      );
      expect(
        PrayerReliabilityLabels.method(CalculationMethod.egyptian),
        'الهيئة المصرية العامة للمساحة',
      );
      expect(
        PrayerReliabilityLabels.method(CalculationMethod.north_america),
        'أمريكا الشمالية (ISNA)',
      );
      expect(PrayerReliabilityLabels.madhab(Madhab.hanafi), 'المذهب الحنفي');
      expect(
        PrayerReliabilityLabels.madhab(Madhab.shafi),
        'الجمهور (شافعي، مالكي، حنبلي)',
      );
    });

    test('web does not claim notification or background alarm support', () {
      final capabilities = NotificationPlatformCapabilities.forTarget(
        isWeb: true,
        targetPlatform: TargetPlatform.android,
      );

      expect(capabilities.canCheckNotificationPermission, isFalse);
      expect(capabilities.supportsLocalNotifications, isFalse);
      expect(capabilities.supportsExactAlarms, isFalse);
      expect(capabilities.supportsNativeAdhanAlarm, isFalse);
      expect(capabilities.userNotice,
          contains('لا تنفذ تذكيراً محلياً قبل الأذان'));
      expect(capabilities.userNotice, contains('لا نضمن'));
    });

    test('supported native platforms expose only their actual diagnostics', () {
      final android = NotificationPlatformCapabilities.forTarget(
        isWeb: false,
        targetPlatform: TargetPlatform.android,
      );
      final ios = NotificationPlatformCapabilities.forTarget(
        isWeb: false,
        targetPlatform: TargetPlatform.iOS,
      );

      expect(android.canCheckNotificationPermission, isTrue);
      expect(android.supportsExactAlarms, isTrue);
      expect(android.supportsBatteryOptimizationDiagnostics, isTrue);
      expect(android.supportsNativeAdhanAlarm, isTrue);
      expect(ios.canCheckNotificationPermission, isTrue);
      expect(ios.supportsLocalNotifications, isTrue);
      expect(ios.supportsExactAlarms, isFalse);
      expect(ios.supportsBatteryOptimizationDiagnostics, isFalse);
      expect(ios.supportsNativeAdhanAlarm, isFalse);
    });
  });
}
