import 'dart:ui' show SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/screens/unified_search_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('shows RTL local-search prompt before a query is entered',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: UnifiedSearchScreen()),
    );

    expect(find.text('البحث في الفردوس'), findsOneWidget);
    expect(find.text('ابدأ البحث'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('unified-search-field')),
          )
          .textDirection,
      TextDirection.rtl,
    );
  });

  testWidgets('source filters expose selection semantics and 48px targets',
      (tester) async {
    final semanticsHandle = tester.ensureSemantics();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: UnifiedSearchScreen()),
    );

    final chips = find.byType(FilterChip);
    expect(chips, findsNWidgets(8));
    final first = tester.widget<FilterChip>(chips.first);
    expect(first.selected, isTrue);
    expect(tester.getSize(chips.first).height, greaterThanOrEqualTo(48));
    final semantics = tester.getSemantics(chips.first);
    expect(semantics.hasFlag(SemanticsFlag.isSelected), isTrue);
    expect(semantics.hasFlag(SemanticsFlag.isButton), isTrue);

    await tester.tap(chips.first);
    await tester.pump();
    expect(tester.widget<FilterChip>(chips.first).selected, isFalse);
    expect(tester.takeException(), isNull);
    semanticsHandle.dispose();
  });

  testWidgets('search remains usable with enlarged system text',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.8)),
          child: child!,
        ),
        home: const UnifiedSearchScreen(),
      ),
    );
    expect(find.byKey(const ValueKey('unified-search-field')), findsOneWidget);
    expect(find.text('ابدأ البحث'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact idle search state avoids overflow with keyboard inset',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            viewInsets: const EdgeInsets.only(bottom: 320),
          ),
          child: child!,
        ),
        home: const UnifiedSearchScreen(),
      ),
    );
    expect(find.byKey(const ValueKey('unified-search-idle')), findsOneWidget);
    expect(tester.takeException(), isNull);

    const searchField = ValueKey('unified-search-field');
    await tester.enterText(find.byKey(searchField), 'abc');
    await tester.pump();
    await tester.tap(find.byTooltip('مسح البحث'));
    await tester.pump();

    expect(find.byKey(const ValueKey('unified-search-idle')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
