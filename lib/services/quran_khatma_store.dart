import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/quran_khatma_plan.dart';

/// مخزن محلي لخطة الختمة الاختيارية، مستقل عن سجل الورد والعلامات.
class QuranKhatmaStore {
  static const String prefsKey = 'quran_khatma_plan_v1';
  static const String autoRecordOnSaveKey =
      'quran_khatma_auto_record_on_save_v1';

  static Future<bool> autoRecordOnSaveEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(autoRecordOnSaveKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setAutoRecordOnSaveEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(autoRecordOnSaveKey, enabled);
    } catch (_) {}
  }

  static Future<QuranKhatmaPlan?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw == null || raw.isEmpty) return null;
      return QuranKhatmaPlan.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(QuranKhatmaPlan plan) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, jsonEncode(plan.toJson()));
    } catch (_) {}
  }

  /// ينشئ خطة تبدأ في الوقت المحدد وبلا أي صفحات سابقة.
  static Future<QuranKhatmaPlan> startNew({
    required QuranKhatmaTargetType targetType,
    required int targetValue,
    DateTime? now,
  }) async {
    final plan = QuranKhatmaPlan(
      startedAt: now ?? DateTime.now(),
      targetType: targetType,
      targetValue: targetValue,
    );
    await save(plan);
    return plan;
  }

  /// يسجل يدويًا صفحة واحدة، ويزيل التكرار ويمنع تجاوز صفحات المصحف.
  static Future<QuranKhatmaPlan?> recordPage(int page) async {
    final plan = await load();
    if (plan == null) return null;
    final updated = plan.recordPage(page);
    if (!identical(updated, plan)) await save(updated);
    return updated;
  }

  static Future<void> delete() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(prefsKey);
    } catch (_) {}
  }
}
