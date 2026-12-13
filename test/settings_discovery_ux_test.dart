import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/providers/comfort_provider.dart';
import 'package:islamic_prayer_app/providers/firdaws_user_provider.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/services/notification_capabilities.dart';
import 'package:islamic_prayer_app/screens/settings_screen.dart';
import 'package:islamic_prayer_app/theme/islamic_theme.dart';
import 'package:islamic_prayer_app/widgets/comfort_settings_section.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('يبحث في الأقسام ويمسح البحث ويعرض حالة عدم وجود نتائج',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_settingsApp());
    await tester.pump(const Duration(milliseconds: 250));

    final search = find.byKey(const ValueKey('settings-search-field'));
    expect(search, findsOneWidget);
    expect(find.text('الراحة والقراءة'), findsOneWidget);
    expect(find.text('الأذان والتنبيهات'), findsOneWidget);

    await tester.enterText(search, 'الصَّلاة');
    await tester.pump();
    expect(find.text('حساب مواقيت الصلاة'), findsOneWidget);
    expect(find.text('الموقع والمدن المحفوظة'), findsNothing);
    expect(
        find.byWidgetPredicate((widget) => widget is DropdownButtonFormField),
        findsNWidgets(2));

    await tester.enterText(search, 'إعداد غير موجود إطلاقاً');
    await tester.pump();
    expect(find.text('لا توجد إعدادات مطابقة'), findsOneWidget);
    expect(find.text('مسح البحث'), findsOneWidget);

    await tester.tap(find.text('مسح البحث'));
    await tester.pump();
    expect(find.text('لا توجد إعدادات مطابقة'), findsNothing);
    expect(find.text('حساب مواقيت الصلاة'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('يحافظ الطي على حالة القسم ويكشف القسم المطابق أثناء البحث',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_settingsApp());
    await tester.pump(const Duration(milliseconds: 250));

    final prayerSection = find.byKey(const ValueKey('settings-section-prayer'));
    await tester.ensureVisible(prayerSection);
    await tester.tap(prayerSection);
    await tester.pump();
    expect(find.text('طريقة الحساب'), findsNothing);

    final search = find.byKey(const ValueKey('settings-search-field'));
    await tester.enterText(search, 'الصلاة');
    await tester.pump();
    expect(
        find.byWidgetPredicate((widget) => widget is DropdownButtonFormField),
        findsNWidgets(2));

    await tester.enterText(search, '');
    await tester.pump();
    expect(find.text('طريقة الحساب'), findsNothing);

    await tester.ensureVisible(prayerSection);
    await tester.tap(prayerSection);
    await tester.pump();
    expect(find.text('طريقة الحساب'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  for (final width in <double>[320, 390]) {
    testWidgets('يعمل RTL مع تكبير النص عند ${width.toInt()}px',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_settingsApp(scale: 1.8));
      await tester.pump(const Duration(milliseconds: 300));

      expect(Directionality.of(tester.element(find.byType(SettingsScreen))),
          TextDirection.rtl);
      expect(
          find.byKey(const ValueKey('settings-search-field')), findsOneWidget);
      expect(find.byType(ComfortSettingsSection), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }
}

Widget _settingsApp({double scale = 1}) {
  const unsupportedNotifications = NotificationPlatformCapabilities(
    platformLabel: 'اختبار',
    canCheckNotificationPermission: false,
    supportsLocalNotifications: false,
    supportsExactAlarms: false,
    supportsBatteryOptimizationDiagnostics: false,
    supportsNativeAdhanAlarm: false,
    userNotice: 'التنبيهات غير متاحة في الاختبار.',
  );

  return MultiProvider(
    providers: [
      ChangeNotifierProvider(
        create: (_) => ComfortProvider(systemReduceMotion: false),
      ),
      ChangeNotifierProvider(create: (_) => SettingsProvider()),
      ChangeNotifierProvider(create: (_) => FirdawsUserProvider()),
    ],
    child: MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: IslamicTheme.getTheme('emerald_gold', isNight: false),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
      home: const SettingsScreen(
        notificationCapabilities: unsupportedNotifications,
      ),
    ),
  );
}
