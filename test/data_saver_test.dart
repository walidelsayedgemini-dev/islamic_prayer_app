import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/providers/data_saver_provider.dart';
import 'package:islamic_prayer_app/widgets/data_saver_settings_tile.dart';
import 'package:islamic_prayer_app/widgets/firdaws_resilient_image.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('defaults off, toggles live, persists, and restores on cold start',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final first = DataSaverProvider();
    await first.init();
    expect(first.isEnabled, isFalse);
    expect(DataSaverProvider.isEnabledGlobally, isFalse);

    await first.setEnabled(true);
    expect(first.isEnabled, isTrue);
    expect(DataSaverProvider.isEnabledGlobally, isTrue);
    expect(
        (await SharedPreferences.getInstance())
            .getBool(DataSaverProvider.preferenceKey),
        isTrue);

    await first.setEnabled(false);
    expect(first.isEnabled, isFalse);
    expect(DataSaverProvider.isEnabledGlobally, isFalse);

    await (await SharedPreferences.getInstance())
        .setBool(DataSaverProvider.preferenceKey, true);
    final restored = DataSaverProvider();
    await restored.init();
    expect(restored.isEnabled, isTrue);
    expect(DataSaverProvider.isEnabledGlobally, isTrue);
  });

  testWidgets('settings tile updates live and remote image uses only fallback',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final provider = DataSaverProvider();
    await provider.init();

    await tester.pumpWidget(
      ChangeNotifierProvider<DataSaverProvider>.value(
        value: provider,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Column(
                children: [
                  DataSaverSettingsTile(),
                  SizedBox(
                    width: 120,
                    height: 80,
                    child: FirdawsResilientImage(
                      networkUrl: 'https://example.invalid/large-art.jpg',
                      fallbackAsset: 'assets/images/themes/lahore_badshahi.jpg',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('توفير البيانات'), findsOneWidget);
    expect(find.byType(Image), findsNWidgets(2));

    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(provider.isEnabled, isTrue);
    expect(find.byType(Image), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image).first);
    expect(image.image, isNot(isA<NetworkImage>()));

    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(provider.isEnabled, isFalse);
    provider.dispose();
  });
}
