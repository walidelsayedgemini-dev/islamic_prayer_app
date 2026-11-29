import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/services/notification_service.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(tz_data.initializeTimeZones);

  group('Quran khatma reminder scheduling', () {
    test(
        'uses the next local occurrence and rolls over after the selected time',
        () {
      final location = tz.getLocation('Africa/Cairo');
      final beforeReminder = tz.TZDateTime(location, 2026, 11, 29, 19, 59);
      final next = NotificationService.nextKhatmaReminderOccurrence(
        location: location,
        now: beforeReminder,
        hour: 20,
        minute: 0,
      );
      expect(next, tz.TZDateTime(location, 2026, 11, 29, 20, 0));

      final afterReminder = tz.TZDateTime(location, 2026, 11, 29, 20, 0);
      final tomorrow = NotificationService.nextKhatmaReminderOccurrence(
        location: location,
        now: afterReminder,
        hour: 20,
        minute: 0,
      );
      expect(tomorrow, tz.TZDateTime(location, 2026, 11, 30, 20, 0));
    });

    test('rejects out-of-range clock values', () {
      final location = tz.getLocation('UTC');
      expect(
        () => NotificationService.nextKhatmaReminderOccurrence(
          location: location,
          now: DateTime.utc(2026, 11, 29),
          hour: 24,
          minute: 0,
        ),
        throwsRangeError,
      );
    });

    test('uses its own notification ID outside prayer and salawat ranges', () {
      const id = NotificationService.khatmaReminderNotificationId;
      expect(id, greaterThanOrEqualTo(3000 + 400));
      expect(id, greaterThan(110));
    });
  });
}
