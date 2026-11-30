import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/services/notification_service.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const nativeChannel = MethodChannel('com.islamic.app/firdaws_native');
  const notificationsChannel =
      MethodChannel('dexterous.com/flutter/local_notifications');
  final notificationCalls = <MethodCall>[];
  final nativeCalls = <MethodCall>[];
  var notificationsEnabled = true;
  var deviceTimeZoneId = 'America/New_York';

  setUp(() {
    notificationCalls.clear();
    nativeCalls.clear();
    notificationsEnabled = true;
    deviceTimeZoneId = 'America/New_York';
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, (call) async {
      nativeCalls.add(call);
      if (call.method == 'getDeviceTimeZoneId') return deviceTimeZoneId;
      return true;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notificationsChannel, (call) async {
      notificationCalls.add(call);
      switch (call.method) {
        case 'initialize':
          return true;
        case 'getNotificationAppLaunchDetails':
          return <String, Object>{'notificationLaunchedApp': false};
        case 'areNotificationsEnabled':
          return notificationsEnabled;
        case 'pendingNotificationRequests':
          return <Map<String, Object?>>[];
        default:
          return null;
      }
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notificationsChannel, null);
  });

  test('denied notification access does not schedule or cancel khatma reminder',
      () async {
    notificationsEnabled = false;
    final result = await NotificationService().scheduleKhatmaReminder(
      hour: 20,
      minute: 0,
    );

    expect(result.status, ReminderNotificationScheduleStatus.permissionDenied);
    expect(
      notificationCalls.where((call) => call.method == 'zonedSchedule'),
      isEmpty,
    );
    expect(
      notificationCalls.where((call) => call.method == 'cancel'),
      isEmpty,
    );
  });

  test('daily khatma schedule uses the device IANA timezone and inexact alarm',
      () async {
    final result = await NotificationService().scheduleKhatmaReminder(
      hour: 20,
      minute: 0,
    );

    expect(result.status, ReminderNotificationScheduleStatus.scheduled);
    expect(result.count, 1);
    expect(tz.local.name, deviceTimeZoneId);
    final scheduleCall =
        notificationCalls.singleWhere((call) => call.method == 'zonedSchedule');
    final arguments = scheduleCall.arguments as Map<Object?, Object?>;
    expect(arguments['id'], NotificationService.khatmaReminderNotificationId);
    final platformSpecifics =
        arguments['platformSpecifics'] as Map<Object?, Object?>;
    expect(platformSpecifics['scheduleMode'], 'inexactAllowWhileIdle');
    expect(arguments['timeZoneName'], deviceTimeZoneId);
    expect(arguments['matchDateTimeComponents'], isNotNull);
    expect(arguments['payload'], NotificationService.khatmaReminderPayload);
    expect(
      notificationCalls.any(
        (call) => call.method == 'requestExactAlarmsPermission',
      ),
      isFalse,
    );
    expect(
      nativeCalls.any((call) => call.method == 'getDeviceTimeZoneId'),
      isTrue,
    );
  });
}
