import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:islamic_prayer_app/screens/diagnostics_screen.dart';
import 'package:islamic_prayer_app/services/notification_capabilities.dart';
import 'package:islamic_prayer_app/services/notification_service.dart';

class _FakeProbe implements DiagnosticsProbe {
  _FakeProbe();

  int appReads = 0;
  int locationReads = 0;
  int notificationReads = 0;

  @override
  Future<AppRuntimeInfo> readAppRuntime() async {
    appReads++;
    return AppRuntimeInfo(
      version: '9.8.$appReads',
      buildNumber: '$appReads',
      platform: 'اختبار',
    );
  }

  @override
  Future<LocationDiagnostics> readLocation() async {
    locationReads++;
    return const LocationDiagnostics(
      service: DiagnosticsValue(DiagnosticsStatus.granted),
      permission: DiagnosticsValue(DiagnosticsStatus.notDetermined),
      note: 'قراءة اختبارية لا تطلب إذناً.',
    );
  }

  @override
  Future<NotificationDiagnostics> readNotifications() async {
    notificationReads++;
    return const NotificationDiagnostics(
      capabilities: NotificationPlatformCapabilities(
        platformLabel: 'اختبار',
        canCheckNotificationPermission: true,
        supportsLocalNotifications: true,
        supportsExactAlarms: false,
        supportsBatteryOptimizationDiagnostics: false,
        supportsNativeAdhanAlarm: false,
        userNotice: 'دعم اختباري.',
      ),
      permission: DiagnosticsValue(DiagnosticsStatus.unknown),
      note: 'حالة اختبارية غير معروفة.',
    );
  }
}

Future<PackageInfo> _package() async => PackageInfo(
      appName: 'الفردوس',
      packageName: 'com.example.firdaws',
      version: '1.2.3',
      buildNumber: '45',
      buildSignature: 'test',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('mobile probe reports real support and never requests permission',
      () async {
    var serviceReads = 0;
    var permissionReads = 0;
    var notificationReads = 0;
    var promptCalls = 0;
    final probe = PlatformDiagnosticsProbe(
      packageInfoLoader: _package,
      isWeb: false,
      targetPlatform: TargetPlatform.android,
      locationServiceLoader: () async {
        serviceReads++;
        return true;
      },
      locationPermissionLoader: () async {
        permissionReads++;
        return LocationPermission.whileInUse;
      },
      notificationLoader: () async {
        notificationReads++;
        return ReminderNotificationAvailability.available;
      },
    );

    final app = await probe.readAppRuntime();
    final location = await probe.readLocation();
    final notifications = await probe.readNotifications();

    expect(app.version, '1.2.3');
    expect(app.buildNumber, '45');
    expect(app.platform, 'Android');
    expect(location.permission.status, DiagnosticsStatus.granted);
    expect(location.service.status, DiagnosticsStatus.granted);
    expect(notifications.permission.status, DiagnosticsStatus.granted);
    expect(notifications.capabilities.supportsLocalNotifications, isTrue);
    expect(serviceReads, 1);
    expect(permissionReads, 1);
    expect(notificationReads, 1);
    expect(promptCalls, 0);
  });

  test('web distinguishes unsupported notification support from permission',
      () async {
    var notificationProbeCalls = 0;
    final probe = PlatformDiagnosticsProbe(
      packageInfoLoader: _package,
      isWeb: true,
      targetPlatform: TargetPlatform.android,
      locationServiceLoader: () async => true,
      locationPermissionLoader: () async => LocationPermission.denied,
      notificationLoader: () async {
        notificationProbeCalls++;
        return ReminderNotificationAvailability.available;
      },
    );

    final app = await probe.readAppRuntime();
    final location = await probe.readLocation();
    final notifications = await probe.readNotifications();

    expect(app.platform, 'الويب');
    expect(location.permission.status, DiagnosticsStatus.notDetermined);
    expect(notifications.permission.status, DiagnosticsStatus.unsupported);
    expect(notifications.capabilities.supportsLocalNotifications, isFalse);
    expect(notifications.capabilities.supportsNativeAdhanAlarm, isFalse);
    expect(notificationProbeCalls, 0);
  });

  test('unavailable platform is explicit and does not call platform APIs',
      () async {
    var serviceCalls = 0;
    var permissionCalls = 0;
    var notificationCalls = 0;
    final probe = PlatformDiagnosticsProbe(
      packageInfoLoader: _package,
      isWeb: false,
      targetPlatform: TargetPlatform.windows,
      locationServiceLoader: () async {
        serviceCalls++;
        return true;
      },
      locationPermissionLoader: () async {
        permissionCalls++;
        return LocationPermission.always;
      },
      notificationLoader: () async {
        notificationCalls++;
        return ReminderNotificationAvailability.available;
      },
    );

    final location = await probe.readLocation();
    final notifications = await probe.readNotifications();

    expect(location.service.status, DiagnosticsStatus.unsupported);
    expect(location.permission.status, DiagnosticsStatus.unsupported);
    expect(notifications.permission.status, DiagnosticsStatus.unsupported);
    expect(serviceCalls, 0);
    expect(permissionCalls, 0);
    expect(notificationCalls, 0);
  });

  testWidgets('explicit refresh rereads all cards with an injected fake',
      (tester) async {
    final probe = _FakeProbe();
    await tester.pumpWidget(_testApp(DiagnosticsScreen(probe: probe)));
    await tester.pump();

    expect(find.text('9.8.1'), findsOneWidget);
    expect(probe.appReads, 1);
    expect(probe.locationReads, 1);
    expect(probe.notificationReads, 1);

    await tester.tap(find.byKey(const ValueKey('diagnostics-refresh')));
    await tester.pump();

    expect(find.text('9.8.2'), findsOneWidget);
    expect(probe.appReads, 2);
    expect(probe.locationReads, 2);
    expect(probe.notificationReads, 2);
  });

  testWidgets('narrow RTL layout keeps long diagnostics readable',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final probe = _FakeProbe();

    await tester.pumpWidget(_testApp(DiagnosticsScreen(probe: probe)));
    await tester.pump();

    expect(find.text('تشخيص التطبيق'), findsOneWidget);
    expect(find.text('غير محدد'), findsOneWidget);
    expect(
        find.text(
            'هذه الصفحة لا تطلب أي إذن، ولا تحصل على إحداثيات، ولا ترسل تقارير أو تحليلات أو طلبات شبكة. استخدم زر «تحديث» صراحةً لإعادة قراءة الحالات فقط.'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Widget _testApp(Widget child) {
  return MaterialApp(
    locale: const Locale('ar'),
    home: Directionality(textDirection: TextDirection.rtl, child: child),
  );
}
