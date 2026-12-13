import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/models/backup_bundle.dart';
import 'package:islamic_prayer_app/screens/backup_screen.dart';
import 'package:islamic_prayer_app/services/backup_service.dart';
import 'package:islamic_prayer_app/widgets/backup_restore_result.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpResult(
    WidgetTester tester, {
    required BackupRestoreReport report,
    Set<BackupCategory> categories = const {},
    VoidCallback? onReturnToApp,
    double textScale = 1,
  }) async {
    await tester.binding.setSurfaceSize(const Size(280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: BackupRestoreResultCard(
                  report: report,
                  categories: categories,
                  onReturnToApp: onReturnToApp,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('success renders exact count, categories and safe return action',
      (tester) async {
    var returned = false;
    await pumpResult(
      tester,
      report: const BackupRestoreReport(restoredCount: 3, attemptedCount: 3),
      categories: const {
        BackupCategory.prayerWorship,
        BackupCategory.preferences,
      },
      onReturnToApp: () => returned = true,
    );

    expect(find.text('اكتملت الاستعادة'), findsOneWidget);
    expect(find.text('عدد التفضيلات المستعادة: 3'), findsOneWidget);
    expect(find.text('عدد المفاتيح التي تمت محاولتها: 3'), findsOneWidget);
    expect(find.textContaining('الصلاة والعبادة'), findsOneWidget);
    expect(find.text('الفئات في هذه الاستعادة: الصلاة والعبادة، التفضيلات'),
        findsOneWidget);

    await tester.ensureVisible(find.text('العودة إلى التطبيق'));
    await tester.tap(find.text('العودة إلى التطبيق'));
    expect(returned, isTrue);
  });

  testWidgets('zero restored is a distinct no-op, not success', (tester) async {
    await pumpResult(
      tester,
      report: const BackupRestoreReport(restoredCount: 0, attemptedCount: 0),
    );

    expect(find.text('لم يحدث أي تغيير'), findsOneWidget);
    expect(find.text('اكتملت الاستعادة'), findsNothing);
    expect(find.text('عدد التفضيلات المستعادة: 0'), findsOneWidget);
    expect(find.textContaining('لم تُستعد أي قيمة'), findsOneWidget);
  });

  testWidgets('failure renders report failure and exact rollback keys',
      (tester) async {
    await pumpResult(
      tester,
      report: const BackupRestoreReport(
        restoredCount: 0,
        attemptedCount: 2,
        failure: 'تعذرت كتابة theme: اختبار',
        rollbackFailures: ['theme', 'madhab'],
      ),
      categories: const {BackupCategory.preferences},
    );

    expect(find.text('تعذّرت الاستعادة'), findsOneWidget);
    expect(find.textContaining('تعذرت كتابة theme'), findsOneWidget);
    expect(
        find.textContaining('مفاتيح تعذّر التراجع عنها (2)'), findsOneWidget);
    expect(find.text('theme، madhab'), findsOneWidget);
    expect(find.text('الفئات في هذه الاستعادة: التفضيلات'), findsOneWidget);
  });

  testWidgets('RTL narrow layout remains renderable with large text',
      (tester) async {
    await pumpResult(
      tester,
      report: const BackupRestoreReport(restoredCount: 1, attemptedCount: 1),
      categories: const {BackupCategory.learning},
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
    expect(find.text('اكتملت الاستعادة'), findsOneWidget);
    expect(find.textContaining('التعلّم والقراءة'), findsOneWidget);
  });

  testWidgets('invalid backup remains visible after the snack bar disappears',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: BackupScreen()));
    await tester.pump(const Duration(milliseconds: 250));
    final payload = find.byWidgetPredicate((widget) =>
        widget is TextField && !widget.obscureText && widget.maxLines != 1);
    expect(payload, findsOneWidget);
    await tester.enterText(payload, 'not JSON');
    await tester.ensureVisible(find.text('تحقق ومعاينة'));
    await tester.tap(find.text('تحقق ومعاينة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(BackupRestoreResultCard), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('تعذّرت الاستعادة'), findsOneWidget);
    expect(find.textContaining('JSON صالح'), findsOneWidget);
    expect(tester.widget<TextField>(payload).controller!.text, 'not JSON');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
