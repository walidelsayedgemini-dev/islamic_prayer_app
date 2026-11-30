import 'package:adhan/adhan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/models/prayer_model.dart';
import 'package:islamic_prayer_app/services/location_clock.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  tearDown(() => LocationClock.setZoneId(null));

  const latitude = 21.4225;
  const longitude = 39.8262;
  final date = DateTime.utc(2026, 11, 23);

  AdvancedPrayerTimes calculate({
    CalculationMethod method = CalculationMethod.umm_al_qura,
    Madhab madhab = Madhab.shafi,
    Map<String, int>? offsets,
  }) =>
      AdvancedPrayerTimes.calculateForDate(
        date: date,
        latitude: latitude,
        longitude: longitude,
        method: method,
        madhab: madhab,
        offsets: offsets,
      );

  List<DateTime> orderedPrayerEvents(AdvancedPrayerTimes result) => [
        result.prayerTimes.fajr,
        result.prayerTimes.sunrise,
        result.prayerTimes.dhuhr,
        result.prayerTimes.asr,
        result.prayerTimes.maghrib,
        result.prayerTimes.isha,
      ];

  group('Prayer model calculation invariants', () {
    test('named calculation methods produce ordered prayer events', () {
      // The package's `other` enum is a zero-angle placeholder rather than a
      // calibrated calculation method, so it is intentionally not asserted as
      // a valid schedule. There are no project-maintained approved exact-time
      // vectors; this test protects chronology without inventing one.
      for (final method in CalculationMethod.values) {
        if (method == CalculationMethod.other) continue;

        final events = orderedPrayerEvents(calculate(method: method));
        for (var index = 1; index < events.length; index++) {
          expect(
            events[index - 1].isBefore(events[index]),
            isTrue,
            reason:
                '$method must order prayer event ${index - 1} before $index',
          );
        }
      }
    });

    test('Hanafi madhhab changes Asr only and places it after Shafi Asr', () {
      final shafi = calculate(madhab: Madhab.shafi).prayerTimes;
      final hanafi = calculate(madhab: Madhab.hanafi).prayerTimes;

      expect(hanafi.asr.isAfter(shafi.asr), isTrue);
      expect(hanafi.fajr.isAtSameMomentAs(shafi.fajr), isTrue);
      expect(hanafi.sunrise.isAtSameMomentAs(shafi.sunrise), isTrue);
      expect(hanafi.dhuhr.isAtSameMomentAs(shafi.dhuhr), isTrue);
      expect(hanafi.maghrib.isAtSameMomentAs(shafi.maghrib), isTrue);
      expect(hanafi.isha.isAtSameMomentAs(shafi.isha), isTrue);
    });

    test('per-prayer minute offsets are applied to their matching events', () {
      const offsets = {
        'fajr': 3,
        'dhuhr': -2,
        'asr': 1,
        'maghrib': -3,
        'isha': 4,
      };
      final baseline = calculate().prayerTimes;
      final adjusted = calculate(offsets: offsets).prayerTimes;
      final baselineTimes = {
        'fajr': baseline.fajr,
        'dhuhr': baseline.dhuhr,
        'asr': baseline.asr,
        'maghrib': baseline.maghrib,
        'isha': baseline.isha,
      };
      final adjustedTimes = {
        'fajr': adjusted.fajr,
        'dhuhr': adjusted.dhuhr,
        'asr': adjusted.asr,
        'maghrib': adjusted.maghrib,
        'isha': adjusted.isha,
      };

      for (final entry in offsets.entries) {
        expect(
          adjustedTimes[entry.key]!.difference(baselineTimes[entry.key]!),
          Duration(minutes: entry.value),
          reason: '${entry.key} offset must not affect another prayer event',
        );
      }
      expect(adjusted.sunrise.isAtSameMomentAs(baseline.sunrise), isTrue);
    });

    test('next fajr follows the location civil date across DST transitions',
        () {
      LocationClock.setZoneId('America/New_York');
      final zone = tz.getLocation('America/New_York');
      final transitionEves = [
        tz.TZDateTime(zone, 2026, 3, 7, 12),
        tz.TZDateTime(zone, 2026, 10, 31, 12),
      ];

      for (final localDate in transitionEves) {
        final today = AdvancedPrayerTimes.calculateForDate(
          date: localDate,
          latitude: 40.7128,
          longitude: -74.0060,
          method: CalculationMethod.north_america,
          madhab: Madhab.shafi,
        );
        final nextLocalDate = LocationClock.nextCalendarDay(localDate);
        final expectedNextLocalDate = tz.TZDateTime(
          zone,
          localDate.year,
          localDate.month,
          localDate.day + 1,
          localDate.hour,
          localDate.minute,
        );
        final tomorrow = AdvancedPrayerTimes.calculateForDate(
          date: nextLocalDate,
          latitude: 40.7128,
          longitude: -74.0060,
          method: CalculationMethod.north_america,
          madhab: Madhab.shafi,
        );

        expect(nextLocalDate.year, expectedNextLocalDate.year);
        expect(nextLocalDate.month, expectedNextLocalDate.month);
        expect(nextLocalDate.day, expectedNextLocalDate.day);
        expect(
          LocationClock.toZone(today.prayerTimes.fajr).day,
          localDate.day,
        );
        expect(today.tomorrowFajr.isAfter(today.prayerTimes.isha), isTrue);
        expect(
          today.tomorrowFajr.isAtSameMomentAs(tomorrow.prayerTimes.fajr),
          isTrue,
        );
        expect(LocationClock.toZone(today.tomorrowFajr).day, nextLocalDate.day);
      }
    });
  });
}
