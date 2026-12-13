import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/services/feature_help_store.dart';
import 'package:islamic_prayer_app/widgets/feature_help.dart';

Widget _host({
  required FeatureHelpFeature feature,
  FeatureHelpStore? store,
  VoidCallback? onSiblingTap,
  MediaQueryData? mediaQuery,
}) {
  final content = MaterialApp(
    builder: (context, child) => mediaQuery == null
        ? child!
        : MediaQuery(data: mediaQuery, child: child!),
    home: Scaffold(
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: ListView(
          children: [
            FeatureHelp(feature: feature, store: store),
            SizedBox(
              height: 240,
              child: Center(
                child: ElevatedButton(
                  onPressed: onSiblingTap,
                  child: const Text('الإجراء الأصلي'),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  return content;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('feature help store persists separate serial flags', () async {
    SharedPreferences.setMockInitialValues({});
    final store = FeatureHelpStore();

    expect(await store.hasSeen(FeatureHelpFeature.quranReader), isFalse);
    expect(await store.hasSeen(FeatureHelpFeature.tasbih), isFalse);
    expect(await store.markSeen(FeatureHelpFeature.quranReader), isTrue);

    final freshStore = FeatureHelpStore();
    expect(await freshStore.hasSeen(FeatureHelpFeature.quranReader), isTrue);
    expect(await freshStore.hasSeen(FeatureHelpFeature.tasbih), isFalse);
    expect(
      (await SharedPreferences.getInstance()).getBool(
        'feature_help_seen_v1_quran_reader',
      ),
      isTrue,
    );
  });

  testWidgets('shows first-use prompt without blocking the original action',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    var siblingTapped = false;

    await tester.pumpWidget(
      _host(
        feature: FeatureHelpFeature.quranReader,
        onSiblingTap: () => siblingTapped = true,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('مساعدة القارئ'), findsOneWidget);
    expect(find.text('تخطي'), findsOneWidget);
    expect(find.text('عرض التفاصيل'), findsOneWidget);

    await tester.tap(find.text('الإجراء الأصلي'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(siblingTapped, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dismisses, persists, and reopens from the help button',
      (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      _host(feature: FeatureHelpFeature.tasbih),
    );
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.text('تخطي'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('مساعدة السبحة'), findsNothing);
    expect(find.text('مساعدة'), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getBool(
        'feature_help_seen_v1_tasbih',
      ),
      isTrue,
    );

    await tester.tap(find.text('مساعدة'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('مساعدة السبحة'), findsOneWidget);
    expect(find.text('تخطي'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reopened default help survives parent rebuilds', (tester) async {
    SharedPreferences.setMockInitialValues({
      'feature_help_seen_v1_tasbih': true,
    });
    await tester.pumpWidget(_host(feature: FeatureHelpFeature.tasbih));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('مساعدة'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('مساعدة السبحة'), findsOneWidget);
    await tester.pumpWidget(_host(feature: FeatureHelpFeature.tasbih));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('مساعدة السبحة'), findsOneWidget);
    expect(find.text('تخطي'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens shared details safely at narrow keyboard-inset size',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(320, 240));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _host(
        feature: FeatureHelpFeature.audioDownloads,
        mediaQuery: const MediaQueryData(
          size: Size(320, 240),
          viewInsets: EdgeInsets.only(bottom: 72),
          textScaler: TextScaler.linear(2),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('مساعدة التنزيلات'), findsOneWidget);
    await tester.ensureVisible(find.text('عرض التفاصيل'));
    await tester.tap(find.text('عرض التفاصيل'));
    await tester.pumpAndSettle();

    expect(find.text('مساعدة التنزيلات'), findsWidgets);
    expect(find.text('راجع حالة الملفات من قائمة الصوتيات.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    expect(find.byTooltip('إغلاق').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();
    expect(find.byType(FeatureHelpDetailsSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
