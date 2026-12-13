import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/tasbih_reset_snapshot.dart';

class TasbihSessionState {
  TasbihSessionState({
    required this.counter,
    required this.target,
    required this.selectedDhikrIndex,
    required this.totalLifetimeTasbih,
    required this.completedChallengesCount,
    required this.vibrationEnabled,
    required this.activeChallengeId,
    required Map<String, int> challengeProgress,
    required this.customChallengeJson,
  }) : challengeProgress = Map.unmodifiable(
          Map<String, int>.from(challengeProgress),
        );

  final int counter;
  final int target;
  final int selectedDhikrIndex;
  final int totalLifetimeTasbih;
  final int completedChallengesCount;
  final bool vibrationEnabled;
  final String? activeChallengeId;
  final Map<String, int> challengeProgress;
  final String? customChallengeJson;
}

class TasbihSessionStore {
  TasbihSessionStore._();

  static const String _snapshotKey = 'tasbih_last_reset_snapshot';
  static Future<void>? _tail;

  static Future<void> waitForIdle() async {
    final tail = _tail;
    if (tail != null) await tail;
  }

  static Future<bool> saveSession({
    required TasbihSessionState state,
    required TasbihResetSnapshot? resetSnapshot,
  }) {
    return _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setInt('tasbih_counter', state.counter)) return false;
      if (!await prefs.setInt('tasbih_target', state.target)) return false;
      if (!await prefs.setInt('tasbih_dhikr_idx', state.selectedDhikrIndex)) {
        return false;
      }
      if (!await prefs.setInt('tasbih_lifetime', state.totalLifetimeTasbih)) {
        return false;
      }
      if (!await prefs.setInt(
          'tasbih_completed_count', state.completedChallengesCount)) {
        return false;
      }
      if (!await prefs.setBool(
          'tasbih_vibration_enabled', state.vibrationEnabled)) {
        return false;
      }
      if (state.activeChallengeId == null) {
        if (!await prefs.remove('tasbih_active_challenge')) return false;
      } else if (!await prefs.setString(
          'tasbih_active_challenge', state.activeChallengeId!)) {
        return false;
      }
      if (!await prefs.setString(
          'tasbih_challenge_progress', jsonEncode(state.challengeProgress))) {
        return false;
      }
      if (state.customChallengeJson == null) {
        if (!await prefs.remove('tasbih_custom_challenge')) return false;
      } else if (!await prefs.setString(
          'tasbih_custom_challenge', state.customChallengeJson!)) {
        return false;
      }

      // Core state is durable before the undo record. On undo, the restored
      // core state is durable before the old record is removed.
      if (resetSnapshot == null) {
        return prefs.remove(_snapshotKey);
      }
      return prefs.setString(
        _snapshotKey,
        jsonEncode(resetSnapshot.toJson()),
      );
    });
  }

  static Future<bool> saveSimpleView(bool enabled) {
    return _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      return prefs.setBool('tasbih_simple_view_enabled', enabled);
    });
  }

  static Future<T> _enqueue<T>(Future<T> Function() operation) {
    final previous = _tail;
    final run = () async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {
          // A failed write must not permanently block later user actions.
        }
      }
      return operation();
    }();

    late final Future<void> idle;
    idle = run.then<void>(
      (_) {
        if (identical(_tail, idle)) _tail = null;
      },
      onError: (Object _, StackTrace __) {
        if (identical(_tail, idle)) _tail = null;
      },
    );
    _tail = idle;
    return run;
  }
}
