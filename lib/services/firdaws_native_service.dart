import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FirdawsNativeService {
  static final FirdawsNativeService _instance =
      FirdawsNativeService._internal();
  factory FirdawsNativeService() => _instance;
  FirdawsNativeService._internal();

  static const MethodChannel _channel =
      MethodChannel('com.islamic.app/firdaws_native');

  bool _initialized = false;

  void Function(String voiceId, String prayerName, int volumePercent)?
      onOpenAdhanScreen;
  void Function(bool isRinging, String voiceId, String prayerName)?
      onAdhanStateChanged;
  VoidCallback? onVolumeUpPressed;
  VoidCallback? onAdhanPlaybackCompleted;
  VoidCallback? onShowInAppSalawatPreview;

  bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<String?> getDeviceTimeZoneId() async {
    if (!isAndroid && !isIOS) return null;
    try {
      final id = await _channel.invokeMethod<String>('getDeviceTimeZoneId');
      final trimmed = id?.trim();
      return trimmed == null || trimmed.isEmpty ? null : trimmed;
    } catch (error) {
      debugPrint('Native getDeviceTimeZoneId error: $error');
      return null;
    }
  }

  Future<void> initialize() async {
    if (_initialized || !isAndroid) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onOpenAdhanScreen':
          final args = (call.arguments as Map?) ?? const {};
          final voiceId = args['voiceId']?.toString() ?? 'madinah';
          final prayerName = args['prayerName']?.toString() ?? 'موعد الصلاة';
          final volumePercent = (args['volumePercent'] as num?)?.toInt() ?? 100;
          onOpenAdhanScreen?.call(voiceId, prayerName, volumePercent);
          break;
        case 'onAdhanStateChanged':
          final args = (call.arguments as Map?) ?? const {};
          final isRinging = args['isRinging'] == true;
          final voiceId = args['voiceId']?.toString() ?? 'madinah';
          final prayerName = args['prayerName']?.toString() ?? 'موعد الصلاة';
          onAdhanStateChanged?.call(isRinging, voiceId, prayerName);
          break;
        case 'onAdhanPlaybackCompleted':
          onAdhanPlaybackCompleted?.call();
          break;
        case 'onVolumeUpPressed':
          onVolumeUpPressed?.call();
          break;
      }
    });
  }

  Future<bool> startAdhanAlarm({
    required String voiceId,
    required String prayerName,
    int volumePercent = 100,
    bool forceRestart = false,
  }) async {
    if (!isAndroid) return false;
    try {
      await _channel.invokeMethod('startAdhanAlarm', {
        'voiceId': voiceId,
        'prayerName': prayerName,
        'volumePercent': volumePercent.clamp(0, 100),
        'forceRestart': forceRestart,
      });
      return true;
    } catch (e) {
      debugPrint('Native startAdhanAlarm error: $e');
      return false;
    }
  }

  Future<bool> stopAdhanAlarm() async {
    if (!isAndroid) return false;
    try {
      await _channel.invokeMethod('stopAdhanAlarm');
      return true;
    } catch (e) {
      debugPrint('Native stopAdhanAlarm error: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> isAdhanRinging() async {
    if (!isAndroid) {
      return const {'isRinging': false, 'voiceId': 'madinah', 'prayerName': ''};
    }
    try {
      final res =
          await _channel.invokeMapMethod<String, dynamic>('isAdhanRinging');
      return res ?? const {'isRinging': false};
    } catch (_) {
      return const {'isRinging': false};
    }
  }

  Future<Map<String, dynamic>> schedulePrayerAlarms(
    List<Map<String, dynamic>> alarms,
  ) async {
    if (!isAndroid) {
      return const {
        'scheduledCount': 0,
        'storedFutureCount': 0,
        'lastPlacedCount': 0,
        'lastPlacedExactCount': 0,
        'lastPlacedInexactCount': 0,
        'lastPlacementExact': false,
        'lastPlacementUsesInexactFallback': false,
      };
    }
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'schedulePrayerAlarms',
        {'alarms': alarms},
      );
      return result ?? const {};
    } catch (e) {
      debugPrint('Native schedulePrayerAlarms error: $e');
      return const {};
    }
  }

  Future<void> updatePrayerWidget({
    required String cityName,
    required String prayerName,
    required int prayerTimeMillis,
    required String prayerTimeLabel,
    required List<Map<String, dynamic>> prayers,
    bool showCityName = false,
  }) async {
    if (!isAndroid && !isIOS) return;
    try {
      final payload = isIOS
          ? buildIOSWidgetPayload(
              cityName: cityName,
              prayerName: prayerName,
              prayerTimeMillis: prayerTimeMillis,
              prayerTimeLabel: prayerTimeLabel,
              showCityName: showCityName,
            )
          : <String, Object>{
              'cityName': cityName,
              'prayerName': prayerName,
              'prayerTimeMillis': prayerTimeMillis,
              'prayerTimeLabel': prayerTimeLabel,
              'prayers': prayers,
            };
      await _channel.invokeMethod('updatePrayerWidget', payload);
    } catch (error) {
      debugPrint('Native updatePrayerWidget error: $error');
    }
  }

  @visibleForTesting
  static Map<String, Object> buildIOSWidgetPayload({
    required String cityName,
    required String prayerName,
    required int prayerTimeMillis,
    required String prayerTimeLabel,
    bool showCityName = false,
    int? updatedAtMillis,
  }) {
    final payload = <String, Object>{
      'version': 1,
      'prayerName': prayerName.trim(),
      'prayerTimeMillis': prayerTimeMillis,
      'prayerTimeLabel': prayerTimeLabel.trim(),
      'updatedAtMillis':
          updatedAtMillis ?? DateTime.now().millisecondsSinceEpoch,
    };
    final city = cityName.trim();
    if (showCityName && city.isNotEmpty) payload['cityName'] = city;
    return payload;
  }

  Future<bool> scheduleTestAdhan({
    required String voiceId,
    required String prayerName,
    required String mode,
    required int volumePercent,
  }) async {
    if (!isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('scheduleTestAdhan', {
            'voiceId': voiceId,
            'prayerName': prayerName,
            'mode': mode,
            'volumePercent': volumePercent,
          }) ??
          false;
    } catch (error) {
      debugPrint('Native scheduleTestAdhan error: $error');
      return false;
    }
  }

  Future<bool> cancelTestAdhan() async {
    if (!isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('cancelTestAdhan') ?? false;
    } catch (error) {
      debugPrint('Native cancelTestAdhan error: $error');
      return false;
    }
  }

  Future<Map<String, dynamic>> getAdhanDiagnostics() async {
    if (!isAndroid) {
      return const {
        'canScheduleExactAlarms': true,
        'notificationsEnabled': true,
        'ignoringBatteryOptimizations': true,
        'canDrawOverlays': true,
        'scheduledCount': 0,
        'storedFutureCount': 0,
        'lastPlacedCount': 0,
        'lastPlacedExactCount': 0,
        'lastPlacedInexactCount': 0,
        'lastPlacementExact': false,
        'lastPlacementUsesInexactFallback': false,
      };
    }
    try {
      final res = await _channel
          .invokeMapMethod<String, dynamic>('getAdhanDiagnostics');
      return res ?? const {};
    } catch (_) {
      return const {};
    }
  }

  Future<void> requestExactAlarmPermission() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('requestExactAlarmPermission');
    } catch (_) {}
  }

  Future<void> requestBatteryOptimizationExemption() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('requestBatteryOptimizationExemption');
    } catch (_) {}
  }

  Future<bool> canDrawOverlays() async {
    if (!isAndroid) return false;
    try {
      final res = await _channel.invokeMethod<bool>('canDrawOverlays');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> requestOverlayPermission() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('requestOverlayPermission');
    } catch (_) {}
  }

  Future<bool> showSalawatOverlayNow() async {
    if (!isAndroid) return false;
    try {
      final shownOverlay =
          await _channel.invokeMethod<bool>('showSalawatOverlayNow');
      return shownOverlay ?? false;
    } catch (e) {
      debugPrint('Native showSalawatOverlayNow error: $e');
      return false;
    }
  }

  Future<void> scheduleSalawatReminders({
    required bool enabled,
    required int intervalMinutes,
    required List<String> customTimes,
  }) async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('scheduleSalawatReminders', {
        'enabled': enabled,
        'intervalMinutes': intervalMinutes,
        'customTimes': customTimes,
      });
    } catch (e) {
      debugPrint('Native scheduleSalawatReminders error: $e');
    }
  }

  Future<Map<String, dynamic>?> consumeNativeLaunchExtras() async {
    if (!isAndroid) return null;
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'consumeNativeLaunchExtras',
      );
      return res;
    } catch (_) {
      return null;
    }
  }

  /// استهلاك عداد النقرات المسجل من الإشعار العائم للصلاة على النبي ﷺ
  Future<int> consumeNativeSalawatTaps() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final count = prefs.getInt('salawat_native_taps') ?? 0;
      if (count > 0) {
        await prefs.setInt('salawat_native_taps', 0);
      }
      return count;
    } catch (_) {
      return 0;
    }
  }
}
