import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/services/compass_heading_service.dart';
import 'package:islamic_prayer_app/utils/compass_utils.dart';

void main() {
  group('compass angle helpers', () {
    test('normalizes circular boundaries and rejects invalid values', () {
      expect(normalizeHeading(360), 0);
      expect(normalizeHeading(720), 0);
      expect(normalizeHeading(-1), 359);
      expect(normalizeHeading(361.5), 1.5);
      expect(normalizeHeading(null), isNull);
      expect(normalizeHeading(double.nan), isNull);
      expect(normalizeHeading(double.infinity), isNull);
      expect(normalizeHeading(double.negativeInfinity), isNull);
    });

    test('smoothing starts at first valid value and crosses north circularly',
        () {
      expect(smoothHeading(double.nan, 350, 0.5), 350);
      expect(smoothHeading(359, 1, 0.5), 0);
      expect(smoothHeading(1, 359, 0.5), 0);
      expect(smoothHeading(10, double.infinity, 0.5), 10);
      expect(smoothHeading(10, 30, 2), 30);
      expect(smoothHeading(10, 30, -1), 10);
    });
  });

  group('CompassHeadingService', () {
    late StreamController<double?> sourceController;
    late DateTime now;
    late CompassHeadingService service;

    setUp(() {
      sourceController = StreamController<double?>.broadcast(sync: true);
      now = DateTime.utc(2026, 11, 29);
      service = CompassHeadingService(
        source: _TestHeadingSource(sourceController.stream),
        staleAfter: const Duration(seconds: 5),
        staleCheckInterval: Duration.zero,
        clock: () => now,
      );
    });

    tearDown(() async {
      await service.dispose();
      await sourceController.close();
    });

    test('first valid sample is the initial smoothed heading, not zero-blended',
        () {
      expect(service.currentState.availability,
          CompassHeadingAvailability.waiting);
      sourceController.add(247);
      expect(service.currentState.isLive, isTrue);
      expect(service.currentState.heading, 247);
    });

    test('null and non-finite samples are ignored and cannot activate sensor',
        () {
      sourceController
        ..add(null)
        ..add(double.nan)
        ..add(double.infinity)
        ..add(double.negativeInfinity);
      expect(service.currentState.isLive, isFalse);
      expect(service.currentState.availability,
          CompassHeadingAvailability.waiting);

      sourceController.add(80);
      final validHeading = service.currentState.heading;
      sourceController
        ..add(null)
        ..add(double.nan)
        ..add(double.infinity);
      expect(service.currentState.isLive, isTrue);
      expect(service.currentState.heading, validHeading);
    });

    test('sample smoothing crosses north and stability uses a circular mean',
        () {
      sourceController.add(359);
      sourceController.add(1);
      expect(service.currentState.heading, closeTo(359.44, 0.001));
      sourceController
        ..add(0)
        ..add(359);
      expect(service.currentState.stability, CompassHeadingStability.stable);
    });

    test('widely spread circular samples are reported as unstable', () {
      sourceController
        ..add(0)
        ..add(90)
        ..add(180)
        ..add(270);
      expect(service.currentState.stability, CompassHeadingStability.unstable);
    });

    test('live status changes to stale exactly at timeout boundary', () {
      sourceController.add(42);
      now = now.add(const Duration(milliseconds: 4999));
      service.refreshStaleness();
      expect(
          service.currentState.availability, CompassHeadingAvailability.live);

      now = now.add(const Duration(milliseconds: 1));
      service.refreshStaleness();
      expect(
          service.currentState.availability, CompassHeadingAvailability.stale);
      expect(service.currentState.isLive, isFalse);
      expect(service.currentState.heading, 42);
    });

    test(
        'a null sample does not refresh freshness; stream closure is unavailable',
        () async {
      sourceController.add(42);
      now = now.add(const Duration(seconds: 4));
      sourceController.add(null);
      now = now.add(const Duration(seconds: 1));
      service.refreshStaleness();
      expect(
          service.currentState.availability, CompassHeadingAvailability.stale);

      await sourceController.close();
      expect(service.currentState.availability,
          CompassHeadingAvailability.unavailable);
      expect(service.currentState.heading, isNull);
    });
  });
}

class _TestHeadingSource implements CompassHeadingSource {
  const _TestHeadingSource(this.stream);

  final Stream<double?> stream;

  @override
  Stream<double?> get headings => stream;
}
