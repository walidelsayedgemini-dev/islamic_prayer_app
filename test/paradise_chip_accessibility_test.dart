import 'dart:ui' show SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/widgets/paradise_ui.dart';

void main() {
  testWidgets(
      'ParadiseChip announces selected state and provides a 48px target',
      (tester) async {
    final semanticsHandle = tester.ensureSemantics();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ParadiseChip(
              label: 'نهاري',
              selected: true,
              onTap: () {},
            ),
          ),
        ),
      ),
    );

    final chip = find.byType(ParadiseChip);
    expect(tester.getSize(chip).height, greaterThanOrEqualTo(48));
    final node = tester.getSemantics(chip);
    expect(node.label, 'نهاري');
    expect(node.hasFlag(SemanticsFlag.isButton), isTrue);
    expect(node.hasFlag(SemanticsFlag.isSelected), isTrue);
    semanticsHandle.dispose();
  });
}
