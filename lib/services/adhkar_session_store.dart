import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/adhkar_session.dart';

/// يحفظ موضع جلسة الأذكار الموجهة وعدّاداتها الشخصية محليًا.
class AdhkarSessionStore {
  /// يبقى المفتاح متوافقًا مع الإصدارات السابقة؛ تغيّر مخطط الحمولة فقط.
  static const String prefsKey = 'adhkar_guided_session_v1';
  static const int schemaVersion = 2;
  static const int _legacySchemaVersion = 1;
  static const int maxCounter = 9999;
  static Future<void>? _writeQueue;

  /// يحمّل فترة محددة، أو آخر فترة اختارها المستخدم عند ترك [period] فارغًا.
  static Future<AdhkarSessionState?> load({
    required Iterable<String> validIds,
    required int itemCount,
    AdhkarSessionPeriod? period,
  }) async {
    if (itemCount <= 0 || itemCount > 100) return null;
    final ids = validIds.toSet();
    if (ids.isEmpty) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final payload = _decodePayload(decoded, ids, itemCount);
      final requested = period ?? payload.selectedPeriod;
      return payload.states[requested];
    } catch (_) {
      return null;
    }
  }

  /// يعيد false عند فشل الحفظ بدل الادعاء بأن الموضع محفوظ.
  ///
  /// تُدمج الحالة الجديدة مع الفترة الأخرى بدل استبدالها، كما تُحوّل حمولة
  /// الإصدار الأول إلى الخريطة الجديدة عند أول حفظ لاحق.
  static Future<bool> save(
    AdhkarSessionState state, {
    required Iterable<String> validIds,
    required int itemCount,
  }) {
    final ids = validIds.toSet();
    return _enqueue(
      () => _saveOnce(state, ids, itemCount),
    );
  }

  /// يمسح الحمولة بعد كل عمليات الحفظ التي سبقت الاستدعاء، وبترتيبها نفسه.
  static Future<bool> clear() => _enqueue(_clearOnce);

  static Future<bool> _enqueue(Future<bool> Function() action) {
    final previous = _writeQueue;
    final operation = previous == null
        ? action()
        : previous.then<bool>(
            (_) => action(),
            onError: (Object _, StackTrace __) => action(),
          );
    late final Future<void> settled;
    void release() {
      if (identical(_writeQueue, settled)) _writeQueue = null;
    }

    settled = operation.then<void>(
      (_) => release(),
      onError: (Object _, StackTrace __) => release(),
    );
    _writeQueue = settled;
    return operation;
  }

  static Future<bool> _saveOnce(
    AdhkarSessionState state,
    Set<String> validIds,
    int itemCount,
  ) async {
    if (!_isValidInput(state, validIds, itemCount)) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final states = <AdhkarSessionPeriod, AdhkarSessionState>{};
      final raw = prefs.getString(prefsKey);
      if (raw != null && raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            states.addAll(_decodePayload(decoded, validIds, itemCount).states);
          }
        } catch (_) {
          // حمولة تالفة: لا تمنع حفظ الحالة الجديدة السليمة.
        }
      }
      states[state.period] = state;
      return await prefs.setString(
        prefsKey,
        jsonEncode(<String, Object>{
          'v': schemaVersion,
          'selectedPeriod': state.period.storageValue,
          'periods': <String, Object>{
            for (final entry in states.entries)
              entry.key.storageValue: _encodeState(entry.value),
          },
        }),
      );
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _clearOnce() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.remove(prefsKey);
    } catch (_) {
      return false;
    }
  }

  static bool _isValidInput(
    AdhkarSessionState state,
    Set<String> validIds,
    int itemCount,
  ) {
    if (itemCount <= 0 || itemCount > 100 || validIds.isEmpty) return false;
    if (state.itemIndex < 0 || state.itemIndex >= itemCount) return false;
    for (final entry in state.counts.entries) {
      if (!validIds.contains(entry.key) ||
          entry.value < 0 ||
          entry.value > maxCounter) {
        return false;
      }
    }
    return true;
  }

  static Map<String, Object> _encodeState(AdhkarSessionState state) =>
      <String, Object>{
        'index': state.itemIndex,
        'counts': state.counts,
        'completed': state.completed,
      };

  static _DecodedPayload _decodePayload(
    Map decoded,
    Set<String> validIds,
    int itemCount,
  ) {
    final version = decoded['v'];
    if (version == schemaVersion) {
      final states = <AdhkarSessionPeriod, AdhkarSessionState>{};
      final rawPeriods = decoded['periods'];
      if (rawPeriods is Map) {
        for (final period in AdhkarSessionPeriod.values) {
          final state = _decodeState(
            rawPeriods[period.storageValue],
            period,
            validIds,
            itemCount,
          );
          if (state != null) states[period] = state;
        }
      }
      final selected = parseAdhkarSessionPeriod(
            decoded['selectedPeriod'] is String
                ? decoded['selectedPeriod'] as String
                : null,
          ) ??
          (states.isNotEmpty ? states.keys.first : AdhkarSessionPeriod.morning);
      return _DecodedPayload(states: states, selectedPeriod: selected);
    }

    if (version == _legacySchemaVersion) {
      final period = parseAdhkarSessionPeriod(
        decoded['period'] is String ? decoded['period'] as String : null,
      );
      if (period == null) return const _DecodedPayload.empty();
      final state = _decodeState(decoded, period, validIds, itemCount);
      return _DecodedPayload(
        states: state == null ? const {} : {period: state},
        selectedPeriod: period,
      );
    }
    return const _DecodedPayload.empty();
  }

  static AdhkarSessionState? _decodeState(
    Object? raw,
    AdhkarSessionPeriod period,
    Set<String> validIds,
    int itemCount,
  ) {
    if (raw is! Map) return null;
    final rawIndex = raw['index'];
    final index =
        rawIndex is int && rawIndex >= 0 && rawIndex < itemCount ? rawIndex : 0;
    final counts = <String, int>{};
    final rawCounts = raw['counts'];
    if (rawCounts is Map) {
      rawCounts.forEach((key, value) {
        if (key is String && validIds.contains(key) && value is int) {
          if (value >= 0 && value <= maxCounter) counts[key] = value;
        }
      });
    }
    return AdhkarSessionState(
      period: period,
      itemIndex: index,
      counts: counts,
      completed: raw['completed'] == true,
    );
  }
}

class _DecodedPayload {
  final Map<AdhkarSessionPeriod, AdhkarSessionState> states;
  final AdhkarSessionPeriod selectedPeriod;

  const _DecodedPayload({
    required this.states,
    required this.selectedPeriod,
  });

  const _DecodedPayload.empty()
      : states = const {},
        selectedPeriod = AdhkarSessionPeriod.morning;
}
