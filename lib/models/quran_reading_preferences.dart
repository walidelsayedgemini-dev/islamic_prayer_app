/// User-controlled Quran typography values.
///
/// The defaults intentionally match the reader's existing ayah typography so
/// opening the new settings surface does not change an existing reader.
class QuranReadingPreferences {
  static const double defaultFontSize = 23.0;
  static const double minFontSize = 16.0;
  static const double maxFontSize = 36.0;

  // Single-ayah view currently uses 1.95. Page view adds its existing 0.10
  // page-layout allowance, retaining its current 2.05 default.
  static const double defaultLineSpacing = 1.95;
  static const double minLineSpacing = 1.4;
  static const double maxLineSpacing = 2.6;

  final double fontSize;
  final double lineSpacing;

  const QuranReadingPreferences({
    this.fontSize = defaultFontSize,
    this.lineSpacing = defaultLineSpacing,
  });

  QuranReadingPreferences copyWith({
    double? fontSize,
    double? lineSpacing,
  }) {
    return QuranReadingPreferences(
      fontSize: fontSize ?? this.fontSize,
      lineSpacing: lineSpacing ?? this.lineSpacing,
    );
  }

  QuranReadingPreferences get validated => QuranReadingPreferences(
        fontSize: _bounded(
          fontSize,
          min: minFontSize,
          max: maxFontSize,
          fallback: defaultFontSize,
        ),
        lineSpacing: _bounded(
          lineSpacing,
          min: minLineSpacing,
          max: maxLineSpacing,
          fallback: defaultLineSpacing,
        ),
      );

  /// Stable field names for backup/import reviewers.
  Map<String, double> get backupValues => <String, double>{
        QuranReadingPreferencesStoreKeys.fontSize: validated.fontSize,
        QuranReadingPreferencesStoreKeys.lineSpacing: validated.lineSpacing,
      };

  static double _bounded(
    double value, {
    required double min,
    required double max,
    required double fallback,
  }) {
    if (!value.isFinite) return fallback;
    return value.clamp(min, max).toDouble();
  }
}

/// Public, stable preference names used by the local store and backup review.
class QuranReadingPreferencesStoreKeys {
  static const String fontSize = 'quran_font_size';
  static const String lineSpacing = 'quran_line_spacing';

  static const List<String> all = <String>[fontSize, lineSpacing];

  const QuranReadingPreferencesStoreKeys._();
}
