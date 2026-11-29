/// A saved location that can be activated as the app's single prayer location.
///
/// Preset coordinates are WGS84 decimal degrees copied from the app's
/// `LocationService.presetCities` catalogue. Preset ids derive from those
/// coordinates (not list order or a translated display name), so they remain
/// stable when the catalogue is reordered or labels are translated.
class SavedPrayerLocation {
  const SavedPrayerLocation({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.origin,
    this.timeZoneId,
  });

  final String id;
  final String name;
  final double latitude;
  final double longitude;

  /// An IANA TZ database id, or null when the location zone is undocumented.
  final String? timeZoneId;

  /// `preset`, `gps`, or `legacy` (an imported pre-feature active location).
  final String origin;

  /// Deterministic id from WGS84 coordinates, rounded to 5 decimal places.
  /// The source prefix keeps a GPS snapshot distinct from a preset at the same
  /// coordinates while repeated saves of either location remain idempotent.
  static String stableIdForCoordinates({
    required String source,
    required double latitude,
    required double longitude,
  }) =>
      '$source:${latitude.toStringAsFixed(5)}:${longitude.toStringAsFixed(5)}';

  bool get hasDocumentedTimeZone =>
      timeZoneId != null && timeZoneId!.trim().isNotEmpty;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        'timeZoneId': timeZoneId,
        'origin': origin,
      };

  static SavedPrayerLocation? tryFromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final name = value['name'];
    final lat = value['latitude'];
    final lng = value['longitude'];
    if (id is! String ||
        id.trim().isEmpty ||
        name is! String ||
        name.trim().isEmpty ||
        lat is! num ||
        lng is! num) {
      return null;
    }
    final latitude = lat.toDouble();
    final longitude = lng.toDouble();
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      return null;
    }
    final rawZone = value['timeZoneId'];
    final zone =
        rawZone is String && rawZone.trim().isNotEmpty ? rawZone.trim() : null;
    final rawOrigin = value['origin'];
    final origin = rawOrigin is String && rawOrigin.trim().isNotEmpty
        ? rawOrigin.trim()
        : 'legacy';
    return SavedPrayerLocation(
      id: id.trim(),
      name: name.trim(),
      latitude: latitude,
      longitude: longitude,
      timeZoneId: zone,
      origin: origin,
    );
  }
}
