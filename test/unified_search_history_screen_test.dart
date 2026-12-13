import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/services/search_history_store.dart';
import 'package:islamic_prayer_app/screens/unified_search_screen.dart';

void main() {
  testWidgets('reopens recent history and supports one-item or all clearing',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      SearchHistoryStore.storageKey: <String>['حجم الخط', 'سيد الاستغفار'],
    });

    await tester.pumpWidget(const MaterialApp(home: UnifiedSearchScreen()));
    await tester.pump();
    await tester.pump();

    expect(
        find.byKey(const ValueKey('unified-search-history')), findsOneWidget);
    expect(find.text('حجم الخط'), findsOneWidget);
    expect(find.text('سيد الاستغفار'), findsOneWidget);

    await tester.tap(find.byTooltip('حذف البحث حجم الخط'));
    await tester.pump();
    expect(find.text('حجم الخط'), findsNothing);
    expect(find.text('سيد الاستغفار'), findsOneWidget);

    await tester.tap(find.text('مسح الكل'));
    await tester.pump();
    expect(find.byKey(const ValueKey('unified-search-idle')), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(home: UnifiedSearchScreen()));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('unified-search-idle')), findsOneWidget);
  });
}
