import 'dart:ui' show SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/settings_screen.dart';
import 'package:islamic_prayer_app/services/location_service.dart';
import 'package:islamic_prayer_app/widgets/paradise_ui.dart';

import 'calm_redesign_test.dart' show wrapQuietApp;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'auto_loc': false,
      'first_run_setup_v1': false,
    });
  });

  testWidgets('ParadiseSection title is exposed as a semantic heading',
      (tester) async {
    final semanticsHandle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: ParadiseSection(
                title: 'عنوان القسم',
                child: SizedBox(height: 20),
              ),
            ),
          ),
        ),
      );

      expect(
        tester
            .getSemantics(find.text('عنوان القسم'))
            .hasFlag(SemanticsFlag.isHeader),
        isTrue,
      );
    } finally {
      semanticsHandle.dispose();
    }
  });

  testWidgets(
      'saved city delete controls have unique Arabic labels and 48px RTL targets at 320x640',
      (tester) async {
    final semanticsHandle = tester.ensureSemantics();
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(wrapQuietApp(const SettingsScreen()));
    await tester.pump(const Duration(milliseconds: 120));

    final settings =
        tester.element(find.byType(SettingsScreen)).read<SettingsProvider>();
    await settings.init();
    final savedCities = [
      LocationService.presetCities
          .singleWhere((city) => city.name == 'تورونتو، كندا'),
      LocationService.presetCities
          .singleWhere((city) => city.name == 'نيويورك، أمريكا'),
    ];
    for (final city in savedCities) {
      await settings.savePresetCity(city);
    }
    await tester.pump(const Duration(milliseconds: 120));

    final labels = savedCities
        .map((city) => 'حذف ${city.name} من المدن المحفوظة')
        .toList();
    expect(labels.toSet(), hasLength(savedCities.length));

    for (var index = 0; index < savedCities.length; index++) {
      final city = savedCities[index];
      final label = labels[index];
      final tooltip = find.byTooltip(label);
      final deleteButton = find.ancestor(
        of: tooltip,
        matching: find.byType(IconButton),
      );

      await tester.ensureVisible(deleteButton);
      await tester.pump();
      expect(tooltip, findsOneWidget);
      expect(deleteButton, findsOneWidget);
      expect(tester.getSemantics(tooltip).getSemanticsData().tooltip, label);
      final targetSize = tester.getSize(deleteButton);
      expect(targetSize.width, greaterThanOrEqualTo(48));
      expect(targetSize.height, greaterThanOrEqualTo(48));

      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      expect(find.text('حذف المدينة المحفوظة؟'), findsOneWidget);
      expect(
        find.text(
          'سيُحذف اختصار "${city.name}" من قائمة السفر فقط. لن تتغير المدينة النشطة أو بيانات الموقع القديمة.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
    }

    semanticsHandle.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
