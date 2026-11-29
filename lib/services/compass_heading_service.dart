import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_compass/flutter_compass.dart';

import '../utils/compass_utils.dart';

/// A narrow interface that makes heading streams replaceable in tests.
abstract class CompassHeadingSource {
  Stream<double?> get headings;
}

/// Production source backed only by flutter_compass (never geolocator heading).
class FlutterCompassHeadingSource implements CompassHeadingSource {
  const FlutterCompassHeadingSource();

  @override
  Stream<double?> get headings =>
      FlutterCompass.events?.map((event) => event.heading) ??
      const Stream<double?>.empty();
}

enum CompassHeadingAvailability { waiting, unavailable, live, stale }

enum CompassHeadingStability { collecting, stable, fair, unstable }

class CompassHeadingSnapshot {
  const CompassHeadingSnapshot({
    required this.heading,
    required this.availability,
    required this.stability,
    required this.lastSampleAt,
  });

  final double? heading;
  final CompassHeadingAvailability availability;
  final CompassHeadingStability stability;
  final DateTime? lastSampleAt;

  bool get isLive =>
      availability == CompassHeadingAvailability.live && heading != null;

  static const waiting = CompassHeadingSnapshot(
    heading: null,
    availability: CompassHeadingAvailability.waiting,
    stability: CompassHeadingStability.collecting,
    lastSampleAt: null,
  );

  static const unavailable = CompassHeadingSnapshot(
    heading: null,
    availability: CompassHeadingAvailability.unavailable,
    stability: CompassHeadingStability.collecting,
    lastSampleAt: null,
  );
}

/// Sanitizes and smooths raw compass values while exposing liveness and a
/// qualitative circular stability estimate from recent *raw* samples.
class CompassHeadingService {
  CompassHeadingService({
    required CompassHeadingSource source,
    this.alpha = 0.22,
    this.staleAfter = const Duration(seconds: 3),
    this.staleCheckInterval = const Duration(milliseconds: 250),
    this.sampleWindow = const Duration(seconds: 4),
    this.requiredSamplesForStability = 4,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _listen(source);
    if (staleCheckInterval > Duration.zero) {
      _staleTimer =
          Timer.periodic(staleCheckInterval, (_) => refreshStaleness());
    }
  }

  final double alpha;
  final Duration staleAfter;
  final Duration staleCheckInterval;
  final Duration sampleWindow;
  final int requiredSamplesForStability;
  final DateTime Function() _clock;
  final StreamController<CompassHeadingSnapshot> _controller =
      StreamController<CompassHeadingSnapshot>.broadcast();
  final List<_TimedHeading> _recentSamples = <_TimedHeading>[];

  StreamSubscription<double?>? _subscription;
  Timer? _staleTimer;
  double? _filteredHeading;
  DateTime? _lastSampleAt;
  CompassHeadingSnapshot _currentState = CompassHeadingSnapshot.waiting;
  bool _disposed = false;

  Stream<CompassHeadingSnapshot> get snapshots => _controller.stream;
  CompassHeadingSnapshot get currentState => _currentState;

  void _listen(CompassHeadingSource source) {
    try {
      _subscription = source.headings.listen(
        _accept,
        onError: (Object _, StackTrace __) => _markUnavailable(),
        onDone: _markUnavailable,
        cancelOnError: false,
      );
    } catch (_) {
      _markUnavailable();
    }
  }

  void _accept(double? rawHeading) {
    if (_disposed) return;
    final normalized = normalizeHeading(rawHeading);
    if (normalized == null) return;

    final now = _clock();
    _filteredHeading = _filteredHeading == null
        ? normalized
        : smoothHeading(_filteredHeading!, normalized, alpha);
    _lastSampleAt = now;
    _recentSamples.add(_TimedHeading(normalized, now));
    _pruneSamples(now);
    _publish(CompassHeadingSnapshot(
      heading: _filteredHeading,
      availability: CompassHeadingAvailability.live,
      stability: _estimateStability(),
      lastSampleAt: now,
    ));
  }

  void _pruneSamples(DateTime now) {
    _recentSamples.removeWhere(
      (sample) => now.difference(sample.timestamp) > sampleWindow,
    );
  }

  CompassHeadingStability _estimateStability() {
    if (_recentSamples.length < requiredSamplesForStability ||
        _recentSamples.isEmpty) {
      return CompassHeadingStability.collecting;
    }
    var sineTotal = 0.0;
    var cosineTotal = 0.0;
    for (final sample in _recentSamples) {
      final radians = sample.heading * math.pi / 180;
      sineTotal += math.sin(radians);
      cosineTotal += math.cos(radians);
    }
    final concentration =
        math.sqrt(sineTotal * sineTotal + cosineTotal * cosineTotal) /
            _recentSamples.length;
    if (concentration >= 0.97) return CompassHeadingStability.stable;
    if (concentration >= 0.82) return CompassHeadingStability.fair;
    return CompassHeadingStability.unstable;
  }

  /// Re-evaluate freshness; public so the exact timeout boundary can be tested
  /// with an injected clock without sleeping.
  void refreshStaleness() {
    if (_disposed ||
        _currentState.availability != CompassHeadingAvailability.live ||
        _lastSampleAt == null) {
      return;
    }
    if (_clock().difference(_lastSampleAt!) >= staleAfter) {
      _publish(CompassHeadingSnapshot(
        heading: _filteredHeading,
        availability: CompassHeadingAvailability.stale,
        stability: _currentState.stability,
        lastSampleAt: _lastSampleAt,
      ));
    }
  }

  void _markUnavailable() {
    if (_disposed) return;
    _filteredHeading = null;
    _lastSampleAt = null;
    _recentSamples.clear();
    _publish(CompassHeadingSnapshot.unavailable);
  }

  void _publish(CompassHeadingSnapshot state) {
    _currentState = state;
    if (!_disposed && !_controller.isClosed) _controller.add(state);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _staleTimer?.cancel();
    await _subscription?.cancel();
    await _controller.close();
  }
}

class _TimedHeading {
  const _TimedHeading(this.heading, this.timestamp);

  final double heading;
  final DateTime timestamp;
}
