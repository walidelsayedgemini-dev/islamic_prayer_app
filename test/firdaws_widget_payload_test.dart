import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/services/firdaws_native_service.dart';

void main() {
  group('iOS prayer widget payload', () {
    test('uses a minimal versioned payload with a stable update timestamp', () {
      final payload = FirdawsNativeService.buildIOSWidgetPayload(
        cityName: '  مكة المكرمة  ',
        prayerName: '  صلاة الفجر  ',
        prayerTimeMillis: 1800000000000,
        prayerTimeLabel: '  ٥:١٢ ص  ',
        updatedAtMillis: 1799999900000,
      );

      expect(payload, {
        'version': 1,
        'prayerName': 'صلاة الفجر',
        'prayerTimeMillis': 1800000000000,
        'prayerTimeLabel': '٥:١٢ ص',
        'updatedAtMillis': 1799999900000,
      });
      expect(payload.keys, isNot(contains('cityName')));
      expect(payload.keys, isNot(contains('coordinates')));
      expect(payload.keys, isNot(contains('prayers')));
    });

    test('includes the city only after explicit opt-in', () {
      final payload = FirdawsNativeService.buildIOSWidgetPayload(
        cityName: ' المدينة المنورة ',
        prayerName: 'العشاء',
        prayerTimeMillis: 1800000000000,
        prayerTimeLabel: '٨:٠٠ م',
        showCityName: true,
        updatedAtMillis: 1799999900000,
      );

      expect(payload['cityName'], 'المدينة المنورة');
      expect(payload.length, 6);
    });

    test('does not include an empty city even after opt-in', () {
      final payload = FirdawsNativeService.buildIOSWidgetPayload(
        cityName: '   ',
        prayerName: 'العصر',
        prayerTimeMillis: 1800000000000,
        prayerTimeLabel: '٣:٤٥ م',
        showCityName: true,
        updatedAtMillis: 1799999900000,
      );

      expect(payload.keys, isNot(contains('cityName')));
    });
  });
}
