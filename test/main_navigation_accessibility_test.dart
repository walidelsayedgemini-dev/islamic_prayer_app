import 'dart:ui' show SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/screens/main_navigation_screen.dart';

void main() {
  testWidgets(
      'bottom destinations expose names, button roles, selected state, and focus order',
      (tester) async {
    final semanticsHandle = tester.ensureSemantics();
    var selectedIndex = 0;
    var navigatedTo = -1;

    await tester.pumpWidget(MaterialApp(
      home: StatefulBuilder(builder: (context, setState) {
        return Scaffold(
          bottomNavigationBar: FirdawsBottomNavigation(
            selectedIndex: selectedIndex,
            onNavigate: (index) {
              navigatedTo = index;
              setState(() => selectedIndex = index);
            },
          ),
        );
      }),
    ));

    const destinations = {
      0: 'اليوم',
      2: 'القبلة',
      4: 'السبحة',
      9: 'المكتبة',
      8: 'المزيد',
    };
    var focusOrder = 0;
    for (final entry in destinations.entries) {
      final finder = find.byKey(ValueKey('bottom-navigation-${entry.key}'));
      final semantics = tester.getSemantics(finder);
      expect(semantics.label, entry.value);
      expect(semantics.hasFlag(SemanticsFlag.isButton), isTrue);
      expect(
          semantics.hasFlag(SemanticsFlag.isInMutuallyExclusiveGroup), isTrue);
      expect(
        semantics.hasFlag(SemanticsFlag.isSelected),
        entry.key == selectedIndex,
      );

      final orderFinder = find.ancestor(
        of: finder,
        matching: find.byType(FocusTraversalOrder),
      );
      final order = tester.widget<FocusTraversalOrder>(orderFinder);
      expect((order.order as NumericFocusOrder).order, focusOrder.toDouble());
      focusOrder++;
    }

    await tester.tap(find.byKey(const ValueKey('bottom-navigation-9')));
    await tester.pump();
    expect(navigatedTo, 9);
    expect(
      tester
          .getSemantics(find.byKey(const ValueKey('bottom-navigation-9')))
          .hasFlag(SemanticsFlag.isSelected),
      isTrue,
    );
    semanticsHandle.dispose();
  });

  testWidgets(
      'desktop sidebar exposes selected destination names and focus order',
      (tester) async {
    final semanticsHandle = tester.ensureSemantics();
    var selectedIndex = 2;
    var navigatedTo = -1;
    await tester.pumpWidget(MaterialApp(
      home: StatefulBuilder(builder: (context, setState) {
        return Scaffold(
          body: SizedBox(
            width: 276,
            height: 800,
            child: FirdawsSidebar(
              selectedIndex: selectedIndex,
              onNavigate: (index) {
                navigatedTo = index;
                setState(() => selectedIndex = index);
              },
            ),
          ),
        );
      }),
    ));

    const destinations = {0: 'اليوم', 2: 'القبلة', 4: 'السبحة', 9: 'المكتبة'};
    var focusOrder = 0;
    for (final entry in destinations.entries) {
      final finder = find.byKey(ValueKey('sidebar-navigation-${entry.key}'));
      final semantics = tester.getSemantics(finder);
      expect(semantics.label, entry.value);
      expect(semantics.hasFlag(SemanticsFlag.isButton), isTrue);
      expect(semantics.hasFlag(SemanticsFlag.isSelected), entry.key == 2);
      final orderFinder = find.ancestor(
        of: finder,
        matching: find.byType(FocusTraversalOrder),
      );
      final order = tester.widget<FocusTraversalOrder>(orderFinder);
      expect((order.order as NumericFocusOrder).order, focusOrder.toDouble());
      focusOrder++;
    }

    await tester.tap(find.byKey(const ValueKey('sidebar-navigation-4')));
    await tester.pump();
    expect(navigatedTo, 4);
    expect(
      tester
          .getSemantics(find.byKey(const ValueKey('sidebar-navigation-4')))
          .hasFlag(SemanticsFlag.isSelected),
      isTrue,
    );
    semanticsHandle.dispose();
  });

  testWidgets('bottom navigation respects enlarged text and reduced motion',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 800),
          textScaler: TextScaler.linear(2.5),
          disableAnimations: true,
        ),
        child: Scaffold(
          bottomNavigationBar: FirdawsBottomNavigation(
            selectedIndex: 0,
            onNavigate: (_) {},
          ),
        ),
      ),
    ));

    expect(tester.takeException(), isNull);
    for (final index in const [0, 2, 4, 9, 8]) {
      final button = find.byKey(ValueKey('bottom-navigation-$index'));
      expect(tester.getSize(button).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      final label = tester.widget<Text>(
        find.descendant(of: button, matching: find.byType(Text)),
      );
      expect(label.maxLines, isNull);
    }
    for (final animatedContainer in tester.widgetList<AnimatedContainer>(
      find.byType(AnimatedContainer),
    )) {
      expect(animatedContainer.duration, Duration.zero);
    }
    expect(tester.takeException(), isNull);
  });
}
