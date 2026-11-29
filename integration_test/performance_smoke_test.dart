import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:islamic_prayer_app/screens/unified_search_screen.dart';
import 'package:islamic_prayer_app/services/unified_search_service.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('mobile search screen and local-search warm-cache smoke',
      (tester) async {
    final startup = Stopwatch()..start();
    await tester.pumpWidget(
      const MaterialApp(home: UnifiedSearchScreen()),
    );
    await tester.pump();
    startup.stop();
    expect(find.byKey(const ValueKey('unified-search-field')), findsOneWidget);

    const query = 'الرحمة';
    final coldSearch = Stopwatch()..start();
    final cold = await UnifiedSearchService.search(query, maxResults: 40);
    coldSearch.stop();

    final warmSearch = Stopwatch()..start();
    final warm = await UnifiedSearchService.search(query, maxResults: 40);
    warmSearch.stop();
    expect(cold, isNotEmpty);
    expect(
      warm.map((result) => result.stableKey).toList(),
      cold.map((result) => result.stableKey).toList(),
      reason: 'Warm-cache search must preserve result identity and ordering.',
    );

    await tester.enterText(
      find.byKey(const ValueKey('unified-search-field')),
      query,
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey(cold.first.stableKey)), findsOneWidget);
    await tester.tap(find.byTooltip('مسح البحث'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('unified-search-idle')),
      findsOneWidget,
    );

    // Measurement is emitted for CI artifacts/logs; absolute limits are not
    // asserted because emulator host speed varies substantially.
    // ignore: avoid_print
    print(
      'PERF_SMOKE startup_ms=${startup.elapsedMilliseconds} '
      'cold_search_ms=${coldSearch.elapsedMilliseconds} '
      'warm_search_ms=${warmSearch.elapsedMilliseconds} '
      'result_count=${cold.length}',
    );
  });
}
