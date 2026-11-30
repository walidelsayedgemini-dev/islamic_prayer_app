import 'dart:ui' show FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:islamic_prayer_app/screens/unified_search_screen.dart';
import 'package:islamic_prayer_app/services/unified_search_service.dart';

String _frameStats(
  String metric,
  List<FrameTiming> frames,
  Duration Function(FrameTiming) selectDuration,
) {
  if (frames.isEmpty) return '$metric=n/a';

  final micros = frames
      .map((frame) => selectDuration(frame).inMicroseconds)
      .toList()
    ..sort();
  int percentile(double fraction) =>
      micros[((micros.length - 1) * fraction).round()];
  final maximum = micros.last;
  return '$metric.frames=${micros.length} '
      '${metric}_p50_ms=${(percentile(0.50) / 1000).toStringAsFixed(2)} '
      '${metric}_p90_ms=${(percentile(0.90) / 1000).toStringAsFixed(2)} '
      '${metric}_max_ms=${(maximum / 1000).toStringAsFixed(2)}';
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('mobile search screen and local-search warm-cache smoke',
      (tester) async {
    final frameTimings = <FrameTiming>[];
    void collectFrameTimings(List<FrameTiming> timings) {
      frameTimings.addAll(timings);
    }

    binding.addTimingsCallback(collectFrameTimings);
    var startupMs = -1;
    var coldSearchMs = -1;
    var warmSearchMs = -1;
    var resultCount = 0;

    try {
      final startup = Stopwatch()..start();
      await tester.pumpWidget(
        const MaterialApp(home: UnifiedSearchScreen()),
      );
      await tester.pump();
      startup.stop();
      startupMs = startup.elapsedMilliseconds;
      expect(
          find.byKey(const ValueKey('unified-search-field')), findsOneWidget);

      const query = 'الرحمة';
      final coldSearch = Stopwatch()..start();
      final cold = await UnifiedSearchService.search(query, maxResults: 40);
      coldSearch.stop();
      coldSearchMs = coldSearch.elapsedMilliseconds;
      resultCount = cold.length;

      final warmSearch = Stopwatch()..start();
      final warm = await UnifiedSearchService.search(query, maxResults: 40);
      warmSearch.stop();
      warmSearchMs = warmSearch.elapsedMilliseconds;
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
    } finally {
      binding.removeTimingsCallback(collectFrameTimings);
      // Values are emitted for comparison and trend inspection only. Device and
      // emulator variance makes fixed timing thresholds unsuitable for this smoke.
      // ignore: avoid_print
      print(
        'PERF_SMOKE startup_ms=$startupMs cold_search_ms=$coldSearchMs '
        'warm_search_ms=$warmSearchMs result_count=$resultCount '
        '${_frameStats('build', frameTimings, (frame) => frame.buildDuration)} '
        '${_frameStats('raster', frameTimings, (frame) => frame.rasterDuration)} '
        '${_frameStats('total', frameTimings, (frame) => frame.totalSpan)}',
      );
    }
  });
}
