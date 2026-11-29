import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/models/saved_prayer_location.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/services/location_clock.dart';
import 'package:islamic_prayer_app/services/location_service.dart';
import 'package:islamic_prayer_app/services/saved_prayer_locations_store.dart';
import 'package:islamic_prayer_app/widgets/manual_city_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('ar'));

  tearDown(() => LocationClock.setZoneId(null));

  test('stable coordinate ids and saved-location rows round-trip in v1 JSON',
      () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const store = SavedPrayerLocationsStore();
    final toronto = LocationService.presetCities
        .singleWhere((city) => city.name == 'تورونتو، كندا');
    final id = SavedPrayerLocation.stableIdForCoordinates(
      source: 'preset',
      latitude: toronto.latitude,
      longitude: toronto.longitude,
    );
    expect(
      id,
      SavedPrayerLocation.stableIdForCoordinates(
        source: 'preset',
        latitude: toronto.latitude,
        longitude: toronto.longitude,
      ),
    );

    final location = SavedPrayerLocation(
      id: id,
      name: toronto.name,
      latitude: toronto.latitude,
      longitude: toronto.longitude,
      timeZoneId: 'America/Toronto',
      origin: 'preset',
    );
    await store.write(prefs, [location]);

    final stored =
        jsonDecode(prefs.getString(SavedPrayerLocationsStore.storageKey)!)
            as Map<String, dynamic>;
    expect(stored['version'], SavedPrayerLocationsStore.schemaVersion);
    expect(stored['locations'], hasLength(1));
    expect(store.read(prefs).single.toJson(), location.toJson());
  });

  test('preset zones distinguish New York and Toronto explicitly', () {
    expect(
      LocationClock.zoneIdForPresetName('نيويورك، أمريكا'),
      'America/New_York',
    );
    expect(
      LocationClock.zoneIdForPresetName('تورونتو، كندا'),
      'America/Toronto',
    );
  });

  test('legacy active city is imported without removing old preferences',
      () async {
    SharedPreferences.setMockInitialValues({
      'auto_loc': false,
      'lat': 30.0444,
      'lng': 31.2357,
      'city_name': 'القاهرة، مصر',
      'tz_id': 'Africa/Cairo',
      'location_source': 'اختيار يدوي من قائمة المدن',
      'calc_method': 2,
      'madhab': 1,
      'offset_fajr': 4,
      'first_run_setup_v1': false,
    });
    final settings = SettingsProvider();
    await settings.init();
    final prefs = await SharedPreferences.getInstance();

    expect(settings.savedPrayerLocations, hasLength(1));
    expect(settings.savedPrayerLocations.single.name, 'القاهرة، مصر');
    expect(settings.savedPrayerLocations.single.timeZoneId, 'Africa/Cairo');
    expect(prefs.getString('city_name'), 'القاهرة، مصر');
    expect(prefs.getDouble('lat'), 30.0444);
    expect(prefs.getDouble('lng'), 31.2357);
    expect(prefs.getString('tz_id'), 'Africa/Cairo');
    expect(prefs.getInt('offset_fajr'), 4);
    final json = jsonDecode(
      prefs.getString(SavedPrayerLocationsStore.storageKey)!,
    ) as Map<String, dynamic>;
    expect(json['version'], SavedPrayerLocationsStore.schemaVersion);
    settings.dispose();
  });

  test('legacy automatic GPS does not trust an old proximity-inferred zone',
      () async {
    SharedPreferences.setMockInitialValues({
      'auto_loc': true,
      'lat': 40.7128,
      'lng': -74.006,
      'city_name': 'نيويورك، أمريكا',
      'location_source': 'GPS الدقيق (أوفلاين)',
      // Older code sometimes persisted this from the nearest preset city.
      'tz_id': 'America/New_York',
      'first_run_setup_v1': false,
    });
    final settings = SettingsProvider();
    await settings.init();
    final prefs = await SharedPreferences.getInstance();

    expect(settings.savedPrayerLocations, hasLength(1));
    expect(settings.savedPrayerLocations.single.timeZoneId, isNull);
    expect(settings.timeZoneId, isNull);
    expect(prefs.getString('tz_id'), isNull);
    expect(
      prefs.getString('tz_id_unverified_legacy_backup'),
      'America/New_York',
    );
    settings.dispose();
  });

  test('saving a preset does not change the active city or prayer settings',
      () async {
    SharedPreferences.setMockInitialValues({
      'auto_loc': false,
      'lat': 24.7136,
      'lng': 46.6753,
      'city_name': 'الرياض، السعودية',
      'tz_id': 'Asia/Riyadh',
      'first_run_setup_v1': false,
      'calc_method': 2,
      'madhab': 1,
    });
    final settings = SettingsProvider();
    await settings.init();
    final toronto = LocationService.presetCities
        .singleWhere((city) => city.name == 'تورونتو، كندا');

    expect(await settings.savePresetCity(toronto), isTrue);
    expect(await settings.savePresetCity(toronto), isFalse);
    expect(settings.cityName, 'الرياض، السعودية');
    expect(settings.latitude, 24.7136);
    expect(settings.longitude, 46.6753);
    expect(settings.timeZoneId, 'Asia/Riyadh');
    expect(settings.calculationMethod.index, 2);
    expect(settings.madhab.index, 1);
    expect(settings.savedPrayerLocations, hasLength(2));
    settings.dispose();
  });

  test('activation selects one saved city for calculations and notifications',
      () async {
    SharedPreferences.setMockInitialValues({
      'auto_loc': false,
      'lat': 24.7136,
      'lng': 46.6753,
      'city_name': 'الرياض، السعودية',
      'tz_id': 'Asia/Riyadh',
      'first_run_setup_v1': false,
      'calc_method': 2,
      'madhab': 1,
    });
    final settings = SettingsProvider();
    await settings.init();
    final newYork = LocationService.presetCities
        .singleWhere((city) => city.name == 'نيويورك، أمريكا');
    await settings.savePresetCity(newYork);
    final location = settings.savedPrayerLocations
        .singleWhere((saved) => saved.name == 'نيويورك، أمريكا');

    expect(await settings.activateSavedLocation(location.id), isTrue);
    expect(settings.cityName, 'نيويورك، أمريكا');
    expect(settings.latitude, newYork.latitude);
    expect(settings.longitude, newYork.longitude);
    expect(settings.timeZoneId, 'America/New_York');
    expect(settings.isAutoLocation, isFalse);
    expect(settings.activeSavedLocationId, location.id);
    expect(settings.calculationMethod.index, 2);
    expect(settings.madhab.index, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('city_name'), 'نيويورك، أمريكا');
    expect(prefs.getBool('auto_loc'), isFalse);
    settings.dispose();
  });

  test('deleting a saved shortcut preserves active legacy location data',
      () async {
    SharedPreferences.setMockInitialValues({
      'auto_loc': false,
      'lat': 24.7136,
      'lng': 46.6753,
      'city_name': 'الرياض، السعودية',
      'tz_id': 'Asia/Riyadh',
      'first_run_setup_v1': false,
    });
    final settings = SettingsProvider();
    await settings.init();
    final toronto = LocationService.presetCities
        .singleWhere((city) => city.name == 'تورونتو، كندا');
    await settings.savePresetCity(toronto);
    final savedToronto = settings.savedPrayerLocations
        .singleWhere((location) => location.name == toronto.name);
    await settings.activateSavedLocation(savedToronto.id);
    await settings.deleteSavedLocation(savedToronto.id);

    final prefs = await SharedPreferences.getInstance();
    expect(settings.cityName, 'تورونتو، كندا');
    expect(settings.timeZoneId, 'America/Toronto');
    expect(
        settings.savedPrayerLocations.any((loc) => loc.id == savedToronto.id),
        isFalse);
    expect(prefs.getString('city_name'), 'تورونتو، كندا');
    expect(prefs.getDouble('lat'), toronto.latitude);
    expect(prefs.getDouble('lng'), toronto.longitude);
    expect(prefs.getString('tz_id'), 'America/Toronto');

    final restored = SettingsProvider();
    await restored.init();
    expect(restored.cityName, 'تورونتو، كندا');
    expect(
        restored.savedPrayerLocations.any((loc) => loc.id == savedToronto.id),
        isFalse);
    settings.dispose();
    restored.dispose();
  });

  test('activating a saved city supersedes an in-flight autodetect', () async {
    SharedPreferences.setMockInitialValues(
        {'auto_loc': true, 'first_run_setup_v1': false});
    final pending = Completer<DetectedLocationResult>();
    final settings = SettingsProvider(locationDetector: () => pending.future);
    await settings.init();
    final toronto = LocationService.presetCities
        .singleWhere((city) => city.name == 'تورونتو، كندا');
    await settings.savePresetCity(toronto);
    final saved = settings.savedPrayerLocations.single;

    final request = settings.refreshCurrentLocation();
    expect(settings.isDetectingLocation, isTrue);
    await settings.activateSavedLocation(saved.id);
    pending.complete(const DetectedLocationResult(
      succeeded: true,
      latitude: 40.7128,
      longitude: -74.006,
      cityArabic: 'نيويورك',
      countryArabic: 'أمريكا',
      displayName: 'نيويورك، أمريكا',
      sourceLabel: 'GPS الدقيق',
    ));
    final staleResult = await request;

    expect(staleResult.succeeded, isFalse);
    expect(settings.cityName, 'تورونتو، كندا');
    expect(settings.timeZoneId, 'America/Toronto');
    expect(settings.isAutoLocation, isFalse);
    expect(settings.isDetectingLocation, isFalse);
    settings.dispose();
  });

  test('GPS matching a preset does not infer a timezone when none is reported',
      () async {
    SharedPreferences.setMockInitialValues(
        {'auto_loc': false, 'first_run_setup_v1': false});
    final settings = SettingsProvider(
      locationDetector: () async => const DetectedLocationResult(
        succeeded: true,
        latitude: 40.7128,
        longitude: -74.006,
        cityArabic: 'نيويورك',
        countryArabic: 'أمريكا',
        displayName: 'نيويورك، أمريكا',
        sourceLabel: 'GPS الدقيق',
      ),
    );
    await settings.init();
    await settings.refreshCurrentLocation();

    expect(settings.cityName, 'نيويورك، أمريكا');
    expect(settings.timeZoneId, isNull);
    expect(LocationClock.zoneId, isNull);
    settings.dispose();
  });

  testWidgets(
      'save-only city picker explains and returns a city without activation',
      (tester) async {
    CityPreset? chosen;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              chosen = await ManualCityPicker.show(
                context,
                selectedCityName: 'الرياض، السعودية',
                saveOnly: true,
              );
            },
            child: const Text('افتح المدن'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('افتح المدن'));
    await tester.pumpAndSettle();
    expect(find.text('حفظ مدينة للسفر'), findsOneWidget);
    expect(find.textContaining('حفظ المدينة لا يغيّر المدينة النشطة'),
        findsOneWidget);
    await tester.enterText(find.byType(TextField), 'تورونتو');
    await tester.pumpAndSettle();
    expect(find.text('تورونتو، كندا'), findsOneWidget);
    await tester.tap(find.text('تورونتو، كندا'));
    await tester.pumpAndSettle();

    expect(chosen?.name, 'تورونتو، كندا');
  });
}
