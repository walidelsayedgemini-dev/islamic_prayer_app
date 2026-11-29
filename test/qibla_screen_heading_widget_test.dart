import 'dart:async';

import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/qibla_screen.dart';
import 'package:islamic_prayer_app/services/compass_heading_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('unconfirmed location prompts instead of using Riyadh defaults',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider();
    final source = _WidgetHeadingSource();
    await tester.pumpWidget(_app(settings, source));
    await tester.pump();

    expect(find.text('أكّد موقعك لاحتساب اتجاه القبلة'), findsOneWidget);
    expect(find.text('اختيار المدينة أو تأكيد الموقع'), findsOneWidget);
    expect(find.text('زاوية القبلة من الشمال'), findsNothing);
    expect(find.text('مدينة مختارة يدوياً'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await source.close();
  });

  testWidgets('injected source distinguishes unavailable, live, and simulation',
      (tester) async {
    final semanticsHandle = tester.ensureSemantics();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({
      'lat': 21.4225,
      'lng': 39.8262,
      'city_name': 'مكة المكرمة',
      'auto_loc': false,
    });
    final settings = SettingsProvider();
    await settings.init();
    expect(settings.hasConfirmedLocation, isTrue);

    final source = _WidgetHeadingSource();
    await tester.pumpWidget(_app(settings, source));
    await tester.pump();
    expect(find.text('بانتظار قراءة صالحة من مستشعر البوصلة'), findsOneWidget);
    final compassSemantics = tester
        .getSemantics(find.byKey(const ValueKey('qibla-compass-semantics')));
    expect(compassSemantics.label, contains('بوصلة القبلة'));
    expect(compassSemantics.label, contains('درجة من الشمال'));
    expect(find.text('مستشعر البوصلة نشط'), findsNothing);
    expect(find.text('القراءة الحية تشير إلى اتجاه القبلة'), findsNothing);

    source.add(
      Qibla(Coordinates(settings.latitude, settings.longitude)).direction,
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('مستشعر البوصلة نشط'), findsOneWidget);
    expect(find.text('القراءة الحية تشير إلى اتجاه القبلة'), findsOneWidget);

    await tester.ensureVisible(find.text('استخدام المحاكاة اليدوية'));
    await tester.pump();
    await tester.tap(find.text('استخدام المحاكاة اليدوية'));
    await tester.pump();
    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(
      slider.semanticFormatterCallback!(45),
      'اتجاه افتراضي 45 درجة',
    );
    expect(find.text('محاكاة يدوية · ليست قراءة حية'), findsOneWidget);
    expect(
        find.text('محاكاة يدوية فقط — لا يمكن تأكيد المحاذاة'), findsOneWidget);
    expect(find.text('القراءة الحية تشير إلى اتجاه القبلة'), findsNothing);

    await tester.ensureVisible(find.text('العودة إلى المستشعر'));
    await tester.pump();
    await tester.tap(find.text('العودة إلى المستشعر'));
    await tester.pump();
    await source.close();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('مستشعر البوصلة غير متاح على هذا الجهاز'), findsOneWidget);
    expect(find.text('مستشعر البوصلة نشط'), findsNothing);
    expect(find.text('لا توجد قراءة حية — لا يمكن تأكيد المحاذاة'),
        findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    semanticsHandle.dispose();
  });
}

Widget _app(SettingsProvider settings, _WidgetHeadingSource source) {
  return ChangeNotifierProvider<SettingsProvider>.value(
    value: settings,
    child: MaterialApp(
      home: QiblaScreen(headingSource: source),
    ),
  );
}

class _WidgetHeadingSource implements CompassHeadingSource {
  final StreamController<double?> _controller =
      StreamController<double?>.broadcast(sync: true);

  @override
  Stream<double?> get headings => _controller.stream;

  void add(double? heading) => _controller.add(heading);

  Future<void> close() => _controller.close();
}
