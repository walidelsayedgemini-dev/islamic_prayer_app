import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/services/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const nativeChannel = MethodChannel('com.islamic.app/firdaws_native');
  const notificationsChannel =
      MethodChannel('dexterous.com/flutter/local_notifications');
  final notificationMethods = <String>[];

  setUp(() {
    notificationMethods.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, (call) async => true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notificationsChannel, (call) async {
      notificationMethods.add(call.method);
      switch (call.method) {
        case 'initialize':
          return true;
        case 'getNotificationAppLaunchDetails':
          return <String, Object>{'notificationLaunchedApp': false};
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

  test('coalesces concurrent plugin initialization', () async {
    final service = NotificationService();
    await Future.wait<void>(<Future<void>>[
      service.initialize(),
      service.initialize(),
      service.initialize(),
    ]);

    expect(
      notificationMethods.where((method) => method == 'initialize'),
      hasLength(1),
    );
    expect(
      notificationMethods.where(
        (method) => method == 'getNotificationAppLaunchDetails',
      ),
      hasLength(1),
    );
  });
}
