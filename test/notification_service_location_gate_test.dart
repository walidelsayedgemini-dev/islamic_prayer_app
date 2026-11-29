import 'package:adhan/adhan.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/models/prayer_model.dart';
import 'package:islamic_prayer_app/services/notification_service.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const nativeChannel = MethodChannel('com.islamic.app/firdaws_native');
  const localNotificationsChannel =
      MethodChannel('dexterous.com/flutter/local_notifications');
  final nativeCalls = <MethodCall>[];
  final localNotificationMethods = <String>[];

  setUp(() {
    nativeCalls.clear();
    localNotificationMethods.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, (call) async {
      nativeCalls.add(call);
      return true;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(localNotificationsChannel, (call) async {
      localNotificationMethods.add(call.method);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(localNotificationsChannel, null);
  });

  Future<void> withAndroidTarget(Future<void> Function() action) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await action();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  AdvancedPrayerTimes prayerTimes(double latitude, double longitude) {
    return AdvancedPrayerTimes.calculate(
      latitude: latitude,
      longitude: longitude,
      method: CalculationMethod.umm_al_qura,
      madhab: Madhab.shafi,
    );
  }

  test(
    'unconfirmed temporary coordinates clear schedules and add no alarms',
    () => withAndroidTarget(() async {
      await NotificationService().scheduleDailyPrayers(
        prayers: prayerTimes(24.7136, 46.6753),
        voiceResource: 'madinah',
        hasConfirmedLocation: false,
        latitude: 24.7136,
        longitude: 46.6753,
        method: CalculationMethod.umm_al_qura,
        madhab: Madhab.shafi,
      );

      final scheduleCalls = nativeCalls
          .where((call) => call.method == 'schedulePrayerAlarms')
          .toList(growable: false);
      expect(scheduleCalls, hasLength(1));
      final arguments = scheduleCalls.single.arguments as Map<Object?, Object?>;
      expect(arguments['alarms'], isEmpty);
      expect(localNotificationMethods, isNot(contains('zonedSchedule')));
    }),
  );

  test(
    'confirmed location continues to schedule prayer alarms',
    () => withAndroidTarget(() async {
      await NotificationService().scheduleDailyPrayers(
        prayers: prayerTimes(30.0444, 31.2357),
        voiceResource: 'madinah',
        hasConfirmedLocation: true,
        preAdhanReminder: false,
        latitude: 30.0444,
        longitude: 31.2357,
        method: CalculationMethod.umm_al_qura,
        madhab: Madhab.shafi,
        locationTimeZoneId: 'America/New_York',
      );

      final scheduleCalls = nativeCalls
          .where((call) => call.method == 'schedulePrayerAlarms')
          .toList(growable: false);
      expect(scheduleCalls, hasLength(1));
      final arguments = scheduleCalls.single.arguments as Map<Object?, Object?>;
      expect(arguments['alarms'], isNotEmpty);
      expect(tz.local.name, 'America/New_York');
    }),
  );
}
