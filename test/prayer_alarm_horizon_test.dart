import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/services/location_clock.dart';
import 'package:islamic_prayer_app/services/notification_service.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  tearDown(() => LocationClock.setZoneId(null));

  test('horizon contains seven civil dates with deterministic labels', () {
    LocationClock.setZoneId('UTC');
    final horizon = NotificationService.buildPrayerAlarmHorizon(
      startDate: DateTime.utc(2026, 11, 30, 12),
    );

    expect(horizon, hasLength(7));
    expect(
      horizon.map((day) => day.label).toList(),
      <String>[
        '2026-11-30',
        '2026-12-01',
        '2026-12-02',
        '2026-12-03',
        '2026-12-04',
        '2026-12-05',
        '2026-12-06',
      ],
    );
  });

  test('horizon alarm IDs are unique and stable for each civil date', () {
    LocationClock.setZoneId('UTC');
    final start = DateTime.utc(2026, 11, 30, 12);
    final horizon = NotificationService.buildPrayerAlarmHorizon(
      startDate: start,
    );
    final repeatedHorizon = NotificationService.buildPrayerAlarmHorizon(
      startDate: start,
    );
    final ids = <int>[
      for (final day in horizon)
        for (var prayerIndex = 1;
            prayerIndex <= NotificationService.prayersPerDay;
            prayerIndex++)
          NotificationService.prayerAlarmIdForDate(day.date, prayerIndex),
    ];
    final repeatedIds = <int>[
      for (final day in repeatedHorizon)
        for (var prayerIndex = 1;
            prayerIndex <= NotificationService.prayersPerDay;
            prayerIndex++)
          NotificationService.prayerAlarmIdForDate(day.date, prayerIndex),
    ];

    expect(ids, hasLength(35));
    expect(ids.toSet(), hasLength(35));
    expect(repeatedIds, ids);
  });

  test('civil date stepping crosses spring DST without a fixed 24-hour step',
      () {
    LocationClock.setZoneId('America/New_York');
    final zone = tz.getLocation('America/New_York');
    final horizon = NotificationService.buildPrayerAlarmHorizon(
      startDate: tz.TZDateTime(zone, 2026, 3, 7, 12),
    );

    expect(horizon.take(3).map((day) => day.label), <String>[
      '2026-03-07',
      '2026-03-08',
      '2026-03-09',
    ]);
    expect(
      horizon[2].date.difference(horizon[1].date),
      const Duration(hours: 23),
    );
  });

  test('civil date stepping crosses autumn DST without a fixed 24-hour step',
      () {
    LocationClock.setZoneId('America/New_York');
    final zone = tz.getLocation('America/New_York');
    final horizon = NotificationService.buildPrayerAlarmHorizon(
      startDate: tz.TZDateTime(zone, 2026, 10, 31, 12),
    );

    expect(horizon.take(3).map((day) => day.label), <String>[
      '2026-10-31',
      '2026-11-01',
      '2026-11-02',
    ]);
    expect(
      horizon[2].date.difference(horizon[1].date),
      const Duration(hours: 25),
    );
  });
}
