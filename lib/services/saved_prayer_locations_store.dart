import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/saved_prayer_location.dart';

/// Versioned JSON persistence for the user's local travel-city list.
class SavedPrayerLocationsStore {
  const SavedPrayerLocationsStore();

  static const String storageKey = 'saved_prayer_locations_v1';
  static const String backupKey = 'saved_prayer_locations_unreadable_backup';
  static const int schemaVersion = 1;

  List<SavedPrayerLocation> read(SharedPreferences preferences) {
    final raw = preferences.getString(storageKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['version'] != schemaVersion) {
        return const [];
      }
      final rows = decoded['locations'];
      if (rows is! List) return const [];
      final byId = <String, SavedPrayerLocation>{};
      for (final row in rows) {
        final location = SavedPrayerLocation.tryFromJson(row);
        if (location != null) byId[location.id] = location;
      }
      return List.unmodifiable(byId.values);
    } on FormatException {
      return const [];
    } on TypeError {
      return const [];
    }
  }

  Future<void> write(
    SharedPreferences preferences,
    List<SavedPrayerLocation> locations,
  ) async {
    // Do not silently destroy a payload written by a newer app or corrupted
    // storage. Keep its original bytes once, then write the supported schema.
    final old = preferences.getString(storageKey);
    if (old != null &&
        !_isSupportedPayload(old) &&
        preferences.getString(backupKey) == null) {
      await preferences.setString(backupKey, old);
    }
    final unique = <String, SavedPrayerLocation>{};
    for (final location in locations) {
      unique[location.id] = location;
    }
    await preferences.setString(
      storageKey,
      jsonEncode({
        'version': schemaVersion,
        'locations':
            unique.values.map((location) => location.toJson()).toList(),
      }),
    );
  }

  bool _isSupportedPayload(String raw) {
    try {
      final value = jsonDecode(raw);
      return value is Map &&
          value['version'] == schemaVersion &&
          value['locations'] is List;
    } catch (_) {
      return false;
    }
  }
}
