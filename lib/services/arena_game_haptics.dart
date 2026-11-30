import 'dart:async';

import 'package:flutter/services.dart';

/// Game-only haptic feedback. Prayer reminders and system haptics are untouched.
class ArenaGameHaptics {
  ArenaGameHaptics._();

  static bool _enabled = true;
  static bool get enabled => _enabled;

  static void setEnabled(bool enabled) {
    _enabled = enabled;
  }

  static void selectionClick() {
    if (_enabled) unawaited(HapticFeedback.selectionClick());
  }

  static void lightImpact() {
    if (_enabled) unawaited(HapticFeedback.lightImpact());
  }

  static void mediumImpact() {
    if (_enabled) unawaited(HapticFeedback.mediumImpact());
  }

  static void heavyImpact() {
    if (_enabled) unawaited(HapticFeedback.heavyImpact());
  }
}
