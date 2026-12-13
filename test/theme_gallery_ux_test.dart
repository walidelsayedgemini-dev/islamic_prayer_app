import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_prayer_app/models/theme_favorites_store.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/theme/islamic_theme.dart';
import 'package:islamic_prayer_app/widgets/unified_theme_hub.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('favorites store canonicalizes aliases and drops invalid keys',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(ThemeFavoritesStore.storageKey, <String>[
      'emerald',
      'kaaba_black_gold',
      'does_not_exist',
      'emerald_gold',
    ]);

    const store = ThemeFavoritesStore();
    final validKeys = IslamicTheme.allThemes.map((theme) => theme.key);
    expect(store.read(prefs, validKeys), <String>{
      'emerald_gold',
      'kaaba_black_gold',
    });

    await store.write(prefs, <String>['not-valid', 'emerald'], validKeys);
    expect(prefs.getStringList(ThemeFavoritesStore.storageKey),
        <String>['emerald_gold']);
  });

  testWidgets('scene preview cancel leaves theme unchanged and Apply commits',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final settings = SettingsProvider();
    await tester.runAsync(settings.init);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: settings,
        child: const MaterialApp(home: ThemeHubSheet()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));

    final search = find.byType(TextField);
    expect(search, findsOneWidget);
    await tester.enterText(search, 'kaaba_black_gold');
    await tester.pump(const Duration(milliseconds: 120));

    final title = find.text(
      FirdawsParadiseRegistry.forKey('kaaba_black_gold').title,
    );
    expect(title, findsOneWidget);
    await tester.tap(title);
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('معاينة قبل التطبيق'), findsOneWidget);
    expect(settings.selectedTheme, 'emerald_gold');
    expect(find.text('بطاقة الصلاة'), findsOneWidget);
    expect(find.text('نمط بطاقة القرآن'), findsOneWidget);

    await tester.ensureVisible(find.text('إلغاء'));
    await tester.tap(find.text('إلغاء'));
    await tester.pump(const Duration(milliseconds: 120));
    expect(settings.selectedTheme, 'emerald_gold');

    await tester.tap(title);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.ensureVisible(find.text('تفعيل هذا المظهر'));
    await tester.tap(find.text('تفعيل هذا المظهر'));
    await tester.pump(const Duration(milliseconds: 120));
    expect(settings.selectedTheme, 'kaaba_black_gold');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme'), 'kaaba_black_gold');

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
