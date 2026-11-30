import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/screens/required_app_update_screen.dart';
import 'package:islamic_prayer_app/services/app_update_service.dart';

void main() {
  testWidgets('mandatory update has no skip path and blocks back navigation',
      (tester) async {
    final status = AppUpdateStatus.required(
      currentVersion: '1.0.4',
      currentBuildNumber: 5,
      latestVersion: '1.0.5',
      latestBuildNumber: 6,
      updateUri: Uri.parse('https://github.com/'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: RequiredAppUpdateScreen(status: status),
      ),
    );

    expect(find.text('تحديث تطبيق الفردوس مطلوب'), findsOneWidget);
    expect(find.text('تحديث التطبيق الآن'), findsOneWidget);
    expect(find.textContaining('لاحقاً'), findsNothing);
    expect(find.byType(PopScope<Object?>), findsOneWidget);
    expect(
        tester.widget<PopScope<Object?>>(find.byType(PopScope<Object?>)).canPop,
        isFalse);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('تحديث تطبيق الفردوس مطلوب'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
