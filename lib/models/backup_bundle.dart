import 'dart:convert';

/// Values accepted by the backup format. Only exact, known application keys
/// with one of these types may ever be restored.
enum BackupValueKind { boolean, integer, decimal, string, stringList }

class BackupBundle {
  const BackupBundle({
    required this.version,
    required this.exportedAt,
    required this.values,
    required this.ignoredKeyCount,
  });

  static const String appId = 'firdaws';
  static const int currentVersion = 2;
  static const int legacyVersion = 1;
  static const int maximumJsonBytes = 1024 * 1024;
  static const int maximumEntries = 128;
  static const int maximumJsonStringBytes = 256 * 1024;
  static const int maximumPlainStringBytes = 8192;
  static const int maximumListItems = 5000;
  static const int maximumListItemLength = 512;

  /// Deliberately excludes SharedPreferences internals, account/profile/private
  /// text, location (including offset-profile coordinate keys), audio and
  /// notification controls, caches, plugin state, and internal snapshot keys.
  static const Map<String, BackupValueKind> allowedPreferenceKinds = {
    // Prayer records and personal progress.
    'firdaws_prayer_logs': BackupValueKind.string,
    'firdaws_mission_progress': BackupValueKind.string,
    'firdaws_unlocked_titles': BackupValueKind.stringList,
    'firdaws_read_surahs': BackupValueKind.stringList,
    'firdaws_claimed_competitions': BackupValueKind.stringList,
    'firdaws_total_dhikr': BackupValueKind.integer,
    'firdaws_istighfar_count': BackupValueKind.integer,
    'firdaws_salawat_count': BackupValueKind.integer,
    'firdaws_missions_total': BackupValueKind.integer,
    'firdaws_competitions_won': BackupValueKind.integer,
    'firdaws_competition_points': BackupValueKind.integer,
    'firdaws_best_streak': BackupValueKind.integer,
    'firdaws_game_journey_v1': BackupValueKind.string,
    'firdaws_arena_experience_v1': BackupValueKind.string,
    // Hasanat game progress; internal snapshot intentionally omitted.
    'hasanat_balance_v1': BackupValueKind.integer,
    'hasanat_lifetime_v1': BackupValueKind.integer,
    'hasanat_owned_skins_v1': BackupValueKind.stringList,
    'hasanat_equipped_skins_v1': BackupValueKind.string,
    'hasanat_event_metrics_v1': BackupValueKind.string,
    'hasanat_claimed_missions_v1': BackupValueKind.stringList,
    'hasanat_unlocked_events_v1': BackupValueKind.stringList,
    'hasanat_active_event_v1': BackupValueKind.string,
    'hasanat_ledger_v1': BackupValueKind.string,
    // Jannati/Quran/tasbih learning progress; no free-form personal profile.
    'jannati_investment_counts_v1': BackupValueKind.string,
    'jannati_cycle_progress_v1': BackupValueKind.string,
    'jannati_daily_date_v1': BackupValueKind.string,
    'jannati_daily_checked_v1': BackupValueKind.stringList,
    'jannati_qa_bookmarks_v1': BackupValueKind.stringList,
    'jannati_best_quiz_v1': BackupValueKind.integer,
    'jannati_quiz_count_v1': BackupValueKind.integer,
    'jannati_deed_logs_v1': BackupValueKind.string,
    'jannati_bonus_points_v1': BackupValueKind.integer,
    'jannati_hadith_reads_count_v1': BackupValueKind.integer,
    'jannati_hadith_read_ids_v1': BackupValueKind.stringList,
    'jannati_tasbih_orchard_trees_v1': BackupValueKind.integer,
    'jannati_tasbih_growth_v1': BackupValueKind.integer,
    'jannati_last_tasbih_tree_v1': BackupValueKind.string,
    'tasbih_daily_v1': BackupValueKind.string,
    'quran_bookmarks_v1': BackupValueKind.string,
    'quran_wird_goal_pages': BackupValueKind.integer,
    'quran_wird_today_v1': BackupValueKind.string,
    'quran_khatma_plan_v1': BackupValueKind.string,
    'quran_khatma_auto_record_on_save_v1': BackupValueKind.boolean,
    // Non-sensitive presentation/accessibility/prayer-calculation settings.
    'calc_method': BackupValueKind.integer,
    'madhab': BackupValueKind.integer,
    'theme': BackupValueKind.string,
    'app_font': BackupValueKind.string,
    'brightness_mode': BackupValueKind.string,
    'comfort_v1_text_scale': BackupValueKind.decimal,
    'comfort_v1_high_contrast': BackupValueKind.boolean,
    'comfort_v1_reduce_motion': BackupValueKind.boolean,
    'jannati_scenery_idx_100': BackupValueKind.integer,
    'jannati_scenery_autocycle_v2': BackupValueKind.boolean,
    'tasbih_backdrop_idx_30': BackupValueKind.integer,
    'ambient_sparkles_enabled': BackupValueKind.boolean,
    'ambient_shape_preset_idx': BackupValueKind.integer,
    'touch_fx_enabled': BackupValueKind.boolean,
    'touch_fx_number': BackupValueKind.integer,
    'touch_fx_autocycle': BackupValueKind.boolean,
    'offset_fajr': BackupValueKind.integer,
    'offset_dhuhr': BackupValueKind.integer,
    'offset_asr': BackupValueKind.integer,
    'offset_maghrib': BackupValueKind.integer,
    'offset_isha': BackupValueKind.integer,
  };

  static const Set<String> _jsonStringKeys = {
    'firdaws_prayer_logs',
    'firdaws_mission_progress',
    'firdaws_game_journey_v1',
    'firdaws_arena_experience_v1',
    'hasanat_equipped_skins_v1',
    'hasanat_event_metrics_v1',
    'hasanat_ledger_v1',
    'jannati_investment_counts_v1',
    'jannati_cycle_progress_v1',
    'jannati_deed_logs_v1',
    'tasbih_daily_v1',
    'quran_bookmarks_v1',
    'quran_wird_today_v1',
    'quran_khatma_plan_v1',
  };

  final int version;
  final DateTime exportedAt;
  final Map<String, Object?> values;
  final int ignoredKeyCount;

  int get entryCount => values.length;

  Map<String, Object?> toPlainJson() => {
        'app': appId,
        'version': currentVersion,
        'exportedAt': exportedAt.toUtc().toIso8601String(),
        'encrypted': false,
        'data': {
          for (final entry in values.entries)
            entry.key: _encodeValue(entry.key, entry.value),
        },
      };

  String toPlainText() => jsonEncode(toPlainJson());

  static BackupBundle capture(Map<String, Object?> preferences,
      {DateTime? exportedAt}) {
    final safeValues = <String, Object?>{};
    for (final key in allowedPreferenceKinds.keys) {
      if (!preferences.containsKey(key)) continue;
      final value = preferences[key];
      _validatePreferenceValue(key, value);
      safeValues[key] = _copyValue(value!);
    }
    final bundle = BackupBundle(
      version: currentVersion,
      exportedAt: (exportedAt ?? DateTime.now()).toUtc(),
      values: Map.unmodifiable(safeValues),
      ignoredKeyCount: 0,
    );
    if (utf8.encode(bundle.toPlainText()).length > maximumJsonBytes) {
      throw const FormatException('حجم النسخة يتجاوز الحد المسموح.');
    }
    return bundle;
  }

  /// Decode a plaintext v1 or v2 backup and discard every non-allowlisted key.
  /// Encrypted v2 envelopes are handled by BackupService after authentication.
  static BackupBundle decodePlaintext(Object? decoded) {
    if (decoded is! Map || decoded['app'] != appId) {
      throw const FormatException('ليست نسخة احتياطية من الفردوس.');
    }
    final version = decoded['version'];
    if (version is! int ||
        (version != legacyVersion && version != currentVersion)) {
      throw const FormatException('إصدار النسخة الاحتياطية غير مدعوم.');
    }
    if (version == legacyVersion &&
        (decoded.containsKey('encrypted') ||
            decoded.containsKey('ciphertext') ||
            decoded.containsKey('encryption'))) {
      throw const FormatException('لا يُقبل إلا الإصدار الأول غير المشفّر.');
    }
    if (version == currentVersion && decoded['encrypted'] != false) {
      throw const FormatException('غلاف النسخة غير صالح أو يتطلب فك التشفير.');
    }
    if (version == currentVersion &&
        (decoded.containsKey('ciphertext') ||
            decoded.containsKey('tag') ||
            decoded.containsKey('encryption'))) {
      throw const FormatException('غلاف النسخة غير المشفّر غير متناسق.');
    }
    final dateValue = decoded['exportedAt'];
    if (dateValue is! String || DateTime.tryParse(dateValue) == null) {
      throw const FormatException('تاريخ النسخة غير صالح.');
    }
    final rawData = decoded['data'];
    if (rawData is! Map || rawData.length > maximumEntries) {
      throw const FormatException('محتوى النسخة غير صالح أو كبير جداً.');
    }

    final values = <String, Object?>{};
    var ignored = 0;
    for (final entry in rawData.entries) {
      if (entry.key is! String || entry.value is! Map) {
        throw const FormatException('عنصر في النسخة ذو بنية غير صالحة.');
      }
      final key = entry.key as String;
      final item = entry.value as Map;
      if (item.length != 2 ||
          !item.containsKey('t') ||
          !item.containsKey('v')) {
        throw const FormatException('قيمة في النسخة ذات بنية غير صالحة.');
      }
      final expectedKind = allowedPreferenceKinds[key];
      if (expectedKind == null) {
        ignored++;
        continue;
      }
      final value = _decodeValue(key, item, expectedKind);
      _validatePreferenceValue(key, value);
      values[key] = _copyValue(value!);
    }
    return BackupBundle(
      version: version,
      exportedAt: DateTime.parse(dateValue).toUtc(),
      values: Map.unmodifiable(values),
      ignoredKeyCount: ignored,
    );
  }

  static Map<String, Object?> _encodeValue(String key, Object? value) {
    _validatePreferenceValue(key, value);
    if (value is bool) return {'t': 'b', 'v': value};
    if (value is int) return {'t': 'i', 'v': value};
    if (value is double) return {'t': 'd', 'v': value};
    if (value is String) return {'t': 's', 'v': value};
    if (value is List<String>) return {'t': 'l', 'v': value};
    throw const FormatException('نوع تفضيل غير مدعوم.');
  }

  static Object? _decodeValue(
      String key, Map<dynamic, dynamic> encoded, BackupValueKind expected) {
    final typeTag = switch (expected) {
      BackupValueKind.boolean => 'b',
      BackupValueKind.integer => 'i',
      BackupValueKind.decimal => 'd',
      BackupValueKind.string => 's',
      BackupValueKind.stringList => 'l',
    };
    if (encoded['t'] != typeTag) {
      throw FormatException('نوع القيمة غير متوافق مع المفتاح: $key');
    }
    final value = encoded['v'];
    if (expected == BackupValueKind.boolean && value is bool) return value;
    if (expected == BackupValueKind.integer && value is int) return value;
    if (expected == BackupValueKind.decimal && value is num && value.isFinite) {
      return value.toDouble();
    }
    if (expected == BackupValueKind.string && value is String) return value;
    if (expected == BackupValueKind.stringList &&
        value is List &&
        value.every((item) => item is String)) {
      return value.cast<String>();
    }
    throw FormatException('قيمة غير صالحة للمفتاح: $key');
  }

  static void _validatePreferenceValue(String key, Object? value) {
    final kind = allowedPreferenceKinds[key];
    if (kind == null) throw FormatException('المفتاح غير مسموح: $key');
    final validType = switch (kind) {
      BackupValueKind.boolean => value is bool,
      BackupValueKind.integer => value is int,
      BackupValueKind.decimal => value is double && value.isFinite,
      BackupValueKind.string => value is String,
      BackupValueKind.stringList => value is List<String>,
    };
    if (!validType) throw FormatException('نوع القيمة غير صالح للمفتاح: $key');

    if (value is int) {
      final validRange = switch (key) {
        'calc_method' => value >= 0 && value <= 20,
        'madhab' => value >= 0 && value <= 3,
        'jannati_scenery_idx_100' => value >= 0 && value <= 99,
        'tasbih_backdrop_idx_30' => value >= 0 && value <= 29,
        'ambient_shape_preset_idx' => value >= 0 && value <= 499,
        'touch_fx_number' => value >= 1 && value <= 200,
        'offset_fajr' ||
        'offset_dhuhr' ||
        'offset_asr' ||
        'offset_maghrib' ||
        'offset_isha' =>
          value >= -15 && value <= 15,
        'quran_wird_goal_pages' => value >= 1 && value <= 604,
        _ => value >= 0 && value <= 2147483647,
      };
      if (!validRange) {
        throw FormatException('قيمة عددية خارج النطاق للمفتاح: $key');
      }
    }
    if (value is double &&
        key == 'comfort_v1_text_scale' &&
        (value < 1.0 || value > 1.6)) {
      throw const FormatException('مقياس النص خارج النطاق المسموح.');
    }
    if (value is String) {
      final maxBytes = _jsonStringKeys.contains(key)
          ? maximumJsonStringBytes
          : maximumPlainStringBytes;
      if (utf8.encode(value).length > maxBytes) {
        throw FormatException('النص أكبر من الحد المسموح للمفتاح: $key');
      }
      if (key == 'theme' && !RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(value)) {
        throw const FormatException('معرّف المظهر غير صالح.');
      }
      if (key == 'brightness_mode' &&
          !const {'day', 'night', 'auto', 'system'}.contains(value)) {
        throw const FormatException('وضع السطوع غير مدعوم.');
      }
      if (_jsonStringKeys.contains(key)) {
        Object? parsed;
        try {
          parsed = jsonDecode(value);
        } catch (_) {
          throw FormatException('نص JSON تالف في المفتاح: $key');
        }
        if (parsed is! Map && parsed is! List) {
          throw FormatException('بنية JSON غير متوقعة للمفتاح: $key');
        }
      }
    }
    if (value is List<String>) {
      if (value.length > maximumListItems ||
          value.any((item) => item.length > maximumListItemLength)) {
        throw FormatException('قائمة أكبر من الحد المسموح للمفتاح: $key');
      }
    }
  }

  static Object _copyValue(Object value) =>
      value is List<String> ? List<String>.unmodifiable(value) : value;
}
