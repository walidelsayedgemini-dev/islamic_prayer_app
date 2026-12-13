import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/widgets/firdaws_modal_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpSheet(
    WidgetTester tester, {
    required Widget sheet,
    Size size = const Size(360, 640),
    double textScale = 1,
    EdgeInsets viewInsets = EdgeInsets.zero,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
            viewInsets: viewInsets,
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: sheet),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('header and footer stay fixed around a long scrollable body',
      (tester) async {
    await pumpSheet(
      tester,
      sheet: FirdawsModalSheet(
        title: 'عنوان ثابت',
        subtitle: 'وصف قصير لا يحتاج إلى تمرير',
        footer: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () {},
            child: const Text('إجراء ثابت'),
          ),
        ),
        child: Column(
          children: List<Widget>.generate(
            40,
            (index) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text('محتوى طويل رقم $index'),
            ),
          ),
        ),
      ),
    );

    expect(find.text('عنوان ثابت'), findsOneWidget);
    expect(find.text('إجراء ثابت'), findsOneWidget);
    expect(find.text('محتوى طويل رقم 39'), findsOneWidget);
    expect(
      tester.getBottomRight(find.text('إجراء ثابت')).dy,
      lessThanOrEqualTo(640),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('provided close callback is used without popping the route',
      (tester) async {
    var closeCalls = 0;
    await pumpSheet(
      tester,
      sheet: FirdawsModalSheet(
        title: 'إغلاق آمن',
        onClose: () => closeCalls += 1,
        child: const Text('المحتوى'),
      ),
    );

    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pump();

    expect(closeCalls, 1);
    expect(find.text('إغلاق آمن'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'keyboard inset and 2x text remain renderable on a narrow RTL view',
      (tester) async {
    await pumpSheet(
      tester,
      size: const Size(320, 360),
      textScale: 2,
      viewInsets: const EdgeInsets.only(bottom: 120),
      sheet: FirdawsModalSheet(
        title: 'نافذة',
        subtitle: 'نص مساعد',
        footer: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () {},
            child: const Text('متابعة'),
          ),
        ),
        child: const Text('محتوى قابل للتمرير في شاشة ضيقة'),
      ),
    );

    expect(find.text('نافذة'), findsOneWidget);
    expect(find.text('متابعة'), findsOneWidget);
    expect(find.byTooltip('إغلاق'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrollBody false gives a nested scrollable a bounded viewport',
      (tester) async {
    await pumpSheet(
      tester,
      sheet: FirdawsModalSheet(
        title: 'قائمة داخلية',
        scrollBody: false,
        footer: const Text('تذييل مثبت'),
        child: ListView.builder(
          key: const ValueKey('nested-list'),
          itemCount: 60,
          itemBuilder: (context, index) => ListTile(
            title: Text('عنصر $index'),
          ),
        ),
      ),
    );

    final list = find.byKey(const ValueKey('nested-list'));
    expect(list, findsOneWidget);
    expect(tester.getSize(list).height, greaterThan(0));
    expect(find.text('تذييل مثبت'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
