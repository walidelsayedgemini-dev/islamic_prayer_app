import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/islamic_audio_data.dart';
import '../models/prayer_alarm_preference.dart';
import '../models/prayer_model.dart';
import 'firdaws_native_service.dart';
import 'location_clock.dart';

enum ReminderNotificationAvailability {
  available,
  permissionDenied,
  unsupportedWeb,
  unsupportedPlatform,
  unknown,
}

enum ReminderNotificationScheduleStatus {
  scheduled,
  cancelled,
  permissionDenied,
  unsupportedWeb,
  unsupportedPlatform,
  notInitialized,
  failed,
}

class ReminderNotificationScheduleResult {
  const ReminderNotificationScheduleResult(
    this.status, {
    this.count = 0,
    this.limited = false,
  });

  final ReminderNotificationScheduleStatus status;
  final int count;

  /// True when the request set or platform capacity limited the horizon.
  final bool limited;
}

@visibleForTesting
class PrayerAlarmHorizonDay {
  const PrayerAlarmHorizonDay({required this.date, required this.label});

  final DateTime date;
  final String label;
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;
  bool _tzConfigured = false;
  Future<void>? _initialization;
  Future<void> _prayerScheduleQueue = Future<void>.value();
  static const String salawatNotificationPayload = 'firdaws:salawat';
  static const String khatmaReminderPayload = 'firdaws:quran_khatma';
  static const int khatmaReminderNotificationId = 5000;
  static const int prayerAlarmHorizonDays = 7;
  static const int prayersPerDay = 5;
  static const int prayerNotificationIdBase = 1000000000;
  static const int preAdhanNotificationIdOffset = 100000000;
  static const int legacyPrayerNotificationIdStart = 1;
  static const int legacyPrayerNotificationIdCapacity = 10;

  /// Android uses AlarmManager and the native playback service for adhan audio.
  static bool shouldScheduleFlutterAdhanFallback({
    required bool isWeb,
    required TargetPlatform platform,
  }) =>
      !isWeb && platform != TargetPlatform.android;

  void Function(int pageIndex)? _navigationHandler;
  int? _pendingNavigationPage;

  void setNavigationHandler(void Function(int pageIndex)? handler) {
    _navigationHandler = handler;
    final pending = _pendingNavigationPage;
    if (handler != null && pending != null) {
      _pendingNavigationPage = null;
      handler(pending);
    }
  }

  void handleNotificationResponse(NotificationResponse response) {
    if (response.payload != salawatNotificationPayload &&
        response.payload != khatmaReminderPayload) {
      return;
    }
    final handler = _navigationHandler;
    final pageIndex = response.payload == salawatNotificationPayload ? 4 : 9;
    if (handler == null) {
      _pendingNavigationPage = pageIndex;
    } else {
      handler(pageIndex);
    }
  }

  /// Reserved only for the optional salawat reminder feature. Prayer alarms
  /// use their own date-derived ID namespaces above the app reminder ranges.
  static const int reminderNotificationIdBase = 3000;
  static const int reminderNotificationIdCapacity = 400;
  static const int iosPendingNotificationLimit = 64;
  static const int iosSalawatNotificationLimit = 40;

  @visibleForTesting
  static List<PrayerAlarmHorizonDay> buildPrayerAlarmHorizon({
    required DateTime startDate,
  }) {
    final locationStart = LocationClock.toZone(startDate);
    final firstCivilDate =
        DateTime(locationStart.year, locationStart.month, locationStart.day);
    return List<PrayerAlarmHorizonDay>.generate(
      prayerAlarmHorizonDays,
      (dayOffset) {
        final date = LocationClock.addCalendarDays(firstCivilDate, dayOffset);
        final label = '${date.year.toString().padLeft(4, '0')}-'
            '${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}';
        return PrayerAlarmHorizonDay(date: date, label: label);
      },
      growable: false,
    );
  }

  @visibleForTesting
  static int prayerAlarmIdForDate(DateTime date, int prayerIndex) {
    if (prayerIndex < 1 || prayerIndex > prayersPerDay) {
      throw RangeError.range(prayerIndex, 1, prayersPerDay, 'prayerIndex');
    }
    final civilDay =
        DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
            Duration.millisecondsPerDay;
    return prayerNotificationIdBase + civilDay * 10 + prayerIndex;
  }

  /// ضبط المنطقة الزمنية المحلية لحزمة timezone بدقة حتى لا تُجدول التنبيهات بتوقيت UTC الخاطئ
  void configureLocalTimezone({
    int? overrideOffsetMillis,
    String? locationTimeZoneId,
  }) {
    if (!_tzConfigured) {
      tz.initializeTimeZones();
      _tzConfigured = true;
    }

    if (locationTimeZoneId != null && locationTimeZoneId.trim().isNotEmpty) {
      try {
        tz.setLocalLocation(tz.getLocation(locationTimeZoneId.trim()));
        return;
      } catch (_) {
        // An invalid saved identifier falls through to the documented device
        // offset fallback instead of preventing notifications from scheduling.
      }
    }

    // Without an explicit, valid IANA id there is not enough information to
    // infer a region or its DST rules. Use only the device's current fixed
    // offset as a conservative fallback; alarm instants remain absolute.
    final targetMillis =
        overrideOffsetMillis ?? DateTime.now().timeZoneOffset.inMilliseconds;
    final fallback = tz.Location(
      'Device/FixedOffset',
      const <int>[tz.minTime],
      const <int>[0],
      <tz.TimeZone>[
        tz.TimeZone(
          targetMillis,
          isDst: false,
          abbreviation: 'Device',
        ),
      ],
    );
    tz.setLocalLocation(fallback);
  }

  Future<void> initialize() {
    if (_isInitialized) return Future<void>.value();
    final inFlight = _initialization;
    if (inFlight != null) return inFlight;
    late final Future<void> trackedInitialization;
    trackedInitialization = _initialize().whenComplete(() {
      if (identical(_initialization, trackedInitialization)) {
        _initialization = null;
      }
    });
    _initialization = trackedInitialization;
    return trackedInitialization;
  }

  Future<void> _initialize() async {
    try {
      configureLocalTimezone();
      await FirdawsNativeService().initialize();

      const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings('@mipmap/ic_launcher');

      const DarwinInitializationSettings initializationSettingsDarwin =
          DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );

      const InitializationSettings initializationSettings =
          InitializationSettings(
        android: initializationSettingsAndroid,
        iOS: initializationSettingsDarwin,
      );

      await flutterLocalNotificationsPlugin.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: handleNotificationResponse,
      );

      final launchDetails = await flutterLocalNotificationsPlugin
          .getNotificationAppLaunchDetails();
      final launchResponse = launchDetails?.notificationResponse;
      if ((launchDetails?.didNotificationLaunchApp ?? false) &&
          launchResponse != null) {
        handleNotificationResponse(launchResponse);
      }

      _isInitialized = true;
    } catch (e) {
      debugPrint('Error initializing NotificationService: $e');
    }
  }

  /// Request notification-related permissions only after a user action.
  Future<bool> requestReminderPermissions() async {
    if (kIsWeb) return false;
    await initialize();
    if (!_isInitialized) return false;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        final notificationGranted =
            await android?.requestNotificationsPermission() ?? false;
        await android?.requestExactAlarmsPermission();
        return notificationGranted;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin>();
        return await ios?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
    } catch (error) {
      debugPrint('Reminder permission request failed: $error');
    }
    return false;
  }

  /// Requests notification permission for a gentle Quran reminder without
  /// asking Android for exact-alarm access.
  Future<bool> requestKhatmaReminderPermissions() async {
    if (kIsWeb) return false;
    await initialize();
    if (!_isInitialized) return false;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        final granted = await android?.requestNotificationsPermission();
        if (granted == true) return true;
        return await checkReminderNotificationAvailability() ==
            ReminderNotificationAvailability.available;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin>();
        return await ios?.requestPermissions(
              alert: true,
              badge: false,
              sound: false,
            ) ??
            false;
      }
    } catch (error) {
      debugPrint('Khatma reminder permission request failed: $error');
    }
    return false;
  }

  /// Schedule a bounded location-date horizon using the selected adhan voice.
  Future<void> scheduleDailyPrayers({
    required AdvancedPrayerTimes prayers,
    required String voiceResource,
    required bool hasConfirmedLocation,
    bool preAdhanReminder = true,
    int preAdhanReminderMinutes = 15,
    Map<String, PrayerAlarmPreference>? alarmPreferences,
    double? latitude,
    double? longitude,
    dynamic method,
    dynamic madhab,
    Map<String, int>? offsets,
    String? locationTimeZoneId,
  }) {
    final queued = _prayerScheduleQueue.then(
      (_) => _scheduleDailyPrayers(
        prayers: prayers,
        voiceResource: voiceResource,
        hasConfirmedLocation: hasConfirmedLocation,
        preAdhanReminder: preAdhanReminder,
        preAdhanReminderMinutes: preAdhanReminderMinutes,
        alarmPreferences: alarmPreferences == null
            ? null
            : Map<String, PrayerAlarmPreference>.from(alarmPreferences),
        latitude: latitude,
        longitude: longitude,
        method: method,
        madhab: madhab,
        offsets: offsets == null ? null : Map<String, int>.from(offsets),
        locationTimeZoneId: locationTimeZoneId,
      ),
    );
    _prayerScheduleQueue = queued.catchError((Object _) {});
    return queued;
  }

  Future<void> _scheduleDailyPrayers({
    required AdvancedPrayerTimes prayers,
    required String voiceResource,
    required bool hasConfirmedLocation,
    bool preAdhanReminder = true,
    int preAdhanReminderMinutes = 15,
    Map<String, PrayerAlarmPreference>? alarmPreferences,
    double? latitude,
    double? longitude,
    dynamic method,
    dynamic madhab,
    Map<String, int>? offsets,
    String? locationTimeZoneId,
  }) async {
    try {
      configureLocalTimezone(locationTimeZoneId: locationTimeZoneId);
      if (!kIsWeb) await _cancelPrayerNotifications(LocationClock.now());

      if (!hasConfirmedLocation) {
        await FirdawsNativeService().schedulePrayerAlarms(
          const <Map<String, dynamic>>[],
        );
        return;
      }

      final now = DateTime.now();
      final nativeAlarms = <Map<String, dynamic>>[];
      final horizon = buildPrayerAlarmHorizon(startDate: LocationClock.now());
      var iosSlotsRemaining = iosPendingNotificationLimit;
      var iosPreAdhanSlotsRemaining = 0;
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        try {
          final pending = await flutterLocalNotificationsPlugin
              .pendingNotificationRequests();
          iosSlotsRemaining = (iosPendingNotificationLimit - pending.length)
              .clamp(0, iosPendingNotificationLimit);
          final enabledPrayerSlotsPerDay = const <String>[
            'fajr',
            'dhuhr',
            'asr',
            'maghrib',
            'isha',
          ]
              .where(
                (key) =>
                    (alarmPreferences?[key] ?? const PrayerAlarmPreference())
                        .isEnabled,
              )
              .length;
          final reservedPrayerSlots = horizon.length * enabledPrayerSlotsPerDay;
          iosPreAdhanSlotsRemaining = (iosSlotsRemaining - reservedPrayerSlots)
              .clamp(0, iosSlotsRemaining);
        } catch (error) {
          // Do not overfill Apple's pending-notification limit when its current
          // usage cannot be inspected.
          iosSlotsRemaining = 0;
          iosPreAdhanSlotsRemaining = 0;
          debugPrint(
              'Could not inspect iOS prayer notification capacity: $error');
        }
      }

      Future<void> addPrayerAlarm({
        required int id,
        required String prayerKey,
        required String prayerName,
        required DateTime prayerTime,
      }) async {
        if (!prayerTime.isAfter(now)) return;

        if (preAdhanReminder) {
          final reminderTime = prayerTime.subtract(
            Duration(minutes: preAdhanReminderMinutes.clamp(5, 60)),
          );
          final canSchedulePreAdhan =
              defaultTargetPlatform != TargetPlatform.iOS ||
                  iosPreAdhanSlotsRemaining > 0;
          if (reminderTime.isAfter(now) && canSchedulePreAdhan) {
            await _schedulePreAdhanReminder(
              id: id + preAdhanNotificationIdOffset,
              prayerName: prayerName,
              scheduledTime: reminderTime,
              minutesBefore: preAdhanReminderMinutes.clamp(5, 60),
            );
            if (defaultTargetPlatform == TargetPlatform.iOS) {
              iosPreAdhanSlotsRemaining--;
              iosSlotsRemaining--;
            }
          }
        }

        final preference =
            alarmPreferences?[prayerKey] ?? const PrayerAlarmPreference();
        if (!preference.isEnabled) return;
        final voice = IslamicAudioLibrary.getAdhanVoiceById(
          preference.voiceId ?? voiceResource,
        );
        final vibrationOnly = preference.mode == PrayerAlarmMode.vibrationOnly;
        nativeAlarms.add({
          'alarmId': id,
          'triggerAtMillis': prayerTime.millisecondsSinceEpoch,
          'voiceId': voice.id,
          'prayerName': prayerName,
          'mode': preference.mode.name,
          'volumePercent': preference.volumePercent.clamp(0, 100),
        });

        if (shouldScheduleFlutterAdhanFallback(
          isWeb: kIsWeb,
          platform: defaultTargetPlatform,
        )) {
          if (defaultTargetPlatform == TargetPlatform.iOS &&
              iosSlotsRemaining <= 0) {
            return;
          }
          await _scheduleSingleAdhanNotificationFallback(
            id: id,
            title: prayerName,
            scheduledTime: prayerTime,
            rawSoundName: voice.rawResourceName,
            vibrationOnly: vibrationOnly,
          );
          if (defaultTargetPlatform == TargetPlatform.iOS) {
            iosSlotsRemaining--;
          }
        }
      }

      final canCalculateHorizon = latitude != null &&
          longitude != null &&
          method != null &&
          madhab != null;
      for (var dayIndex = 0; dayIndex < horizon.length; dayIndex++) {
        final horizonDay = horizon[dayIndex];
        final dayPrayers = canCalculateHorizon
            ? AdvancedPrayerTimes.calculateForDate(
                date: horizonDay.date,
                latitude: latitude,
                longitude: longitude,
                method: method,
                madhab: madhab,
                offsets: offsets,
              )
            : dayIndex == 0
                ? prayers
                : null;
        if (dayPrayers == null) continue;

        final prayerEntries = <({
          int index,
          String key,
          String name,
          DateTime time,
        })>[
          (
            index: 1,
            key: 'fajr',
            name: 'صلاة الفجر',
            time: dayPrayers.prayerTimes.fajr,
          ),
          (
            index: 2,
            key: 'dhuhr',
            name: 'صلاة الظهر',
            time: dayPrayers.prayerTimes.dhuhr,
          ),
          (
            index: 3,
            key: 'asr',
            name: 'صلاة العصر',
            time: dayPrayers.prayerTimes.asr,
          ),
          (
            index: 4,
            key: 'maghrib',
            name: 'صلاة المغرب',
            time: dayPrayers.prayerTimes.maghrib,
          ),
          (
            index: 5,
            key: 'isha',
            name: 'صلاة العشاء',
            time: dayPrayers.prayerTimes.isha,
          ),
        ];
        for (final prayer in prayerEntries) {
          await addPrayerAlarm(
            id: prayerAlarmIdForDate(horizonDay.date, prayer.index),
            prayerKey: prayer.key,
            prayerName: prayer.name,
            prayerTime: prayer.time,
          );
        }
      }

      // Native Android placement counts are returned separately from persisted
      // future alarms; the caller may use them for truthful diagnostics.
      await FirdawsNativeService().schedulePrayerAlarms(nativeAlarms);
    } catch (e) {
      debugPrint('Error scheduling prayers: $e');
    }
  }

  Future<void> _cancelPrayerNotifications(DateTime nowAtLocation) async {
    try {
      final currentDay = DateTime.utc(
            nowAtLocation.year,
            nowAtLocation.month,
            nowAtLocation.day,
          ).millisecondsSinceEpoch ~/
          Duration.millisecondsPerDay;
      final pending =
          await flutterLocalNotificationsPlugin.pendingNotificationRequests();
      for (final request in pending) {
        final id = request.id;
        if ((id >= legacyPrayerNotificationIdStart &&
                id <
                    legacyPrayerNotificationIdStart +
                        legacyPrayerNotificationIdCapacity) ||
            (id >= 101 && id < 101 + legacyPrayerNotificationIdCapacity)) {
          await flutterLocalNotificationsPlugin.cancel(id);
          continue;
        }
        final firstDay = currentDay - prayerAlarmHorizonDays;
        final lastDay = currentDay + prayerAlarmHorizonDays;
        if (_isPrayerNotificationInDateRange(
              id,
              base: prayerNotificationIdBase,
              firstDay: firstDay,
              lastDay: lastDay,
            ) ||
            _isPrayerNotificationInDateRange(
              id,
              base: prayerNotificationIdBase + preAdhanNotificationIdOffset,
              firstDay: firstDay,
              lastDay: lastDay,
            )) {
          await flutterLocalNotificationsPlugin.cancel(id);
        }
      }
    } catch (error) {
      debugPrint('Could not clear previous prayer notifications: $error');
    }
  }

  static bool _isPrayerNotificationInDateRange(
    int id, {
    required int base,
    required int firstDay,
    required int lastDay,
  }) {
    final offset = id - base;
    if (offset < 0) return false;
    final day = offset ~/ 10;
    final prayerIndex = offset % 10;
    return day >= firstDay &&
        day <= lastDay &&
        prayerIndex >= 1 &&
        prayerIndex <= prayersPerDay;
  }

  Future<void> _scheduleSingleAdhanNotificationFallback({
    required int id,
    required String title,
    required DateTime scheduledTime,
    required String rawSoundName,
    required bool vibrationOnly,
  }) async {
    if (!shouldScheduleFlutterAdhanFallback(
      isWeb: kIsWeb,
      platform: defaultTargetPlatform,
    )) {
      return;
    }
    final channelId =
        vibrationOnly ? 'adhan_v4_vibration_only' : 'adhan_v4_$rawSoundName';
    try {
      await flutterLocalNotificationsPlugin.zonedSchedule(
        id,
        '🕌 $title',
        'حيّ على الصلاة.. حان الآن موعد $title',
        tz.TZDateTime.from(scheduledTime, tz.local),
        NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            'تنبيهات الأذان ($rawSoundName)',
            channelDescription:
                'بث الأذان بصوت المؤذن المختار في الوقت المحدد بدقة',
            importance: Importance.max,
            priority: Priority.max,
            sound: vibrationOnly
                ? null
                : RawResourceAndroidNotificationSound(rawSoundName),
            playSound: !vibrationOnly,
            enableVibration: vibrationOnly,
            onlyAlertOnce: true,
            fullScreenIntent: true,
            ongoing: true,
            autoCancel: false,
            category: AndroidNotificationCategory.alarm,
          ),
          iOS: DarwinNotificationDetails(
            sound: vibrationOnly ? null : '$rawSoundName.mp3',
            presentSound: !vibrationOnly,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.alarmClock,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {
      try {
        await flutterLocalNotificationsPlugin.zonedSchedule(
          id,
          '🕌 $title',
          'حيّ على الصلاة.. حان الآن موعد $title',
          tz.TZDateTime.from(scheduledTime, tz.local),
          NotificationDetails(
            android: AndroidNotificationDetails(
              channelId,
              'تنبيهات الأذان ($rawSoundName)',
              channelDescription:
                  'بث الأذان بصوت المؤذن المختار في الوقت المحدد بدقة',
              importance: Importance.max,
              priority: Priority.max,
              sound: vibrationOnly
                  ? null
                  : RawResourceAndroidNotificationSound(rawSoundName),
              playSound: !vibrationOnly,
              enableVibration: vibrationOnly,
              onlyAlertOnce: true,
              fullScreenIntent: true,
            ),
            iOS: DarwinNotificationDetails(
              sound: vibrationOnly ? null : '$rawSoundName.mp3',
              presentSound: !vibrationOnly,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      } catch (e) {
        debugPrint('Fallback adhan schedule failed: $e');
      }
    }
  }

  Future<void> _schedulePreAdhanReminder({
    required int id,
    required String prayerName,
    required DateTime scheduledTime,
    required int minutesBefore,
  }) async {
    if (kIsWeb) return;
    try {
      await flutterLocalNotificationsPlugin.zonedSchedule(
        id,
        '⏰ اقتربت $prayerName — استعد الآن',
        'اقتربت الصلاة! بقي $minutesBefore دقيقة على الأذان، حيّ على الوضوء والاستعداد 🌿',
        tz.TZDateTime.from(scheduledTime, tz.local),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'pre_adhan_v4',
            'تنبيه صوتي قبل الصلاة (اقتربت الصلاة)',
            channelDescription:
                'تنبيه صوتي قبل الأذان بالمدة التي اختارها المستخدم',
            importance: Importance.max,
            priority: Priority.high,
            sound: RawResourceAndroidNotificationSound('pre_adhan_alert'),
            playSound: true,
            enableVibration: true,
            onlyAlertOnce: true,
          ),
          iOS: DarwinNotificationDetails(
            sound: 'pre_adhan_alert.wav',
            presentSound: true,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (e) {
      debugPrint('Pre-adhan schedule error: $e');
    }
  }

  /// Checks device notification access without requesting or changing any
  /// permission. Web is intentionally reported as foreground-only.
  Future<ReminderNotificationAvailability>
      checkReminderNotificationAvailability() async {
    if (kIsWeb) return ReminderNotificationAvailability.unsupportedWeb;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        final enabled = await android?.areNotificationsEnabled();
        if (enabled == true) return ReminderNotificationAvailability.available;
        if (enabled == false) {
          return ReminderNotificationAvailability.permissionDenied;
        }
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin>();
        final permissions = await ios?.checkPermissions();
        if (permissions?.isEnabled == true) {
          return ReminderNotificationAvailability.available;
        }
        if (permissions != null) {
          return ReminderNotificationAvailability.permissionDenied;
        }
      } else {
        return ReminderNotificationAvailability.unsupportedPlatform;
      }
    } catch (error) {
      debugPrint('Reminder permission check failed: $error');
    }
    return ReminderNotificationAvailability.unknown;
  }

  @visibleForTesting
  static tz.TZDateTime nextKhatmaReminderOccurrence({
    required tz.Location location,
    required DateTime now,
    required int hour,
    required int minute,
  }) {
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      throw RangeError('Invalid local reminder time.');
    }
    final zonedNow = tz.TZDateTime.from(now, location);
    var next = tz.TZDateTime(
      location,
      zonedNow.year,
      zonedNow.month,
      zonedNow.day,
      hour,
      minute,
    );
    if (!next.isAfter(zonedNow)) {
      next = tz.TZDateTime(
        location,
        zonedNow.year,
        zonedNow.month,
        zonedNow.day + 1,
        hour,
        minute,
      );
    }
    return next;
  }

  Future<ReminderNotificationScheduleResult>
      cancelKhatmaReminderNotification() async {
    if (kIsWeb) {
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.unsupportedWeb,
      );
    }
    try {
      await flutterLocalNotificationsPlugin
          .cancel(khatmaReminderNotificationId);
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.cancelled,
      );
    } catch (error) {
      debugPrint('Khatma reminder cancellation failed: $error');
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.failed,
      );
    }
  }

  /// Schedules one repeating, silent, inexact daily reminder in local time.
  /// This never requests or uses exact-alarm access.
  Future<ReminderNotificationScheduleResult> scheduleKhatmaReminder({
    required int hour,
    required int minute,
  }) async {
    if (kIsWeb) {
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.unsupportedWeb,
      );
    }
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.unsupportedPlatform,
      );
    }
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.failed,
      );
    }
    if (!_isInitialized) await initialize();
    if (!_isInitialized) {
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.notInitialized,
      );
    }
    final availability = await checkReminderNotificationAvailability();
    if (availability == ReminderNotificationAvailability.permissionDenied) {
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.permissionDenied,
      );
    }
    if (availability != ReminderNotificationAvailability.available) {
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.failed,
      );
    }

    await cancelKhatmaReminderNotification();
    final deviceTimeZoneId = await FirdawsNativeService().getDeviceTimeZoneId();
    configureLocalTimezone(locationTimeZoneId: deviceTimeZoneId);
    final scheduledAt = nextKhatmaReminderOccurrence(
      location: tz.local,
      now: DateTime.now(),
      hour: hour,
      minute: minute,
    );
    try {
      await flutterLocalNotificationsPlugin.zonedSchedule(
        khatmaReminderNotificationId,
        'وردك من القرآن',
        'حان وقت متابعة خطة ختمتك. افتح المصحف بالقدر الذي يناسبك.',
        scheduledAt,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'firdaws_quran_khatma',
            'تذكير خطة الختمة',
            channelDescription: 'تذكير يومي اختياري لمتابعة خطة ختمة القرآن',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            playSound: false,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: false,
            presentSound: false,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
        payload: khatmaReminderPayload,
      );
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.scheduled,
        count: 1,
      );
    } catch (error) {
      debugPrint('Khatma reminder scheduling failed: $error');
      await cancelKhatmaReminderNotification();
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.failed,
      );
    }
  }

  /// Cancels only the salawat reminder namespace (3000..3399).
  Future<ReminderNotificationScheduleResult>
      cancelSalawatReminderNotifications() async {
    if (kIsWeb) {
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.unsupportedWeb,
      );
    }
    try {
      final pending =
          await flutterLocalNotificationsPlugin.pendingNotificationRequests();
      for (final request in pending) {
        final id = request.id;
        if (id >= reminderNotificationIdBase &&
            id < reminderNotificationIdBase + reminderNotificationIdCapacity) {
          await flutterLocalNotificationsPlugin.cancel(id);
        }
      }
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.cancelled,
      );
    } catch (error) {
      debugPrint('Reminder cancellation failed: $error');
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.failed,
      );
    }
  }

  /// Schedules a bounded set of local reminders using only IDs 3000..3399.
  /// Does not request permissions and never claims success when scheduling
  /// fails. Callers should refresh the schedule when the app next resumes.
  Future<ReminderNotificationScheduleResult> scheduleSalawatReminders({
    required List<DateTime> occurrences,
  }) async {
    if (kIsWeb) {
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.unsupportedWeb,
      );
    }
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.unsupportedPlatform,
      );
    }

    final cancellation = await cancelSalawatReminderNotifications();
    if (cancellation.status == ReminderNotificationScheduleStatus.failed) {
      return cancellation;
    }
    if (occurrences.isEmpty) {
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.cancelled,
      );
    }
    if (!_isInitialized) {
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.notInitialized,
      );
    }
    final availability = await checkReminderNotificationAvailability();
    if (availability == ReminderNotificationAvailability.permissionDenied) {
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.permissionDenied,
      );
    }
    if (availability != ReminderNotificationAvailability.available) {
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.failed,
      );
    }

    configureLocalTimezone();
    final upcoming = occurrences
        .where((time) => time.isAfter(DateTime.now()))
        .toList(growable: false);
    var platformCapacity = reminderNotificationIdCapacity;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        // Leave capacity for prayer alarms and other app notifications. The
        // salawat feature itself never consumes more than 40 of iOS's 64 slots.
        final pending =
            await flutterLocalNotificationsPlugin.pendingNotificationRequests();
        platformCapacity = (iosPendingNotificationLimit - pending.length)
            .clamp(0, iosSalawatNotificationLimit);
      } catch (error) {
        debugPrint(
            'Could not inspect iOS pending notification capacity: $error');
        return const ReminderNotificationScheduleResult(
          ReminderNotificationScheduleStatus.failed,
        );
      }
    }
    final bounded = upcoming.take(platformCapacity).toList(growable: false);
    final limited = upcoming.length > bounded.length ||
        occurrences.length >= reminderNotificationIdCapacity;
    if (bounded.isEmpty) {
      if (upcoming.isNotEmpty && limited) {
        return const ReminderNotificationScheduleResult(
          ReminderNotificationScheduleStatus.scheduled,
          limited: true,
        );
      }
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.cancelled,
      );
    }
    try {
      for (var index = 0; index < bounded.length; index++) {
        await flutterLocalNotificationsPlugin.zonedSchedule(
          reminderNotificationIdBase + index,
          'تذكير بالصلاة على النبي ﷺ',
          'اللهم صلِّ وسلم على نبينا محمد',
          tz.TZDateTime.from(bounded[index], tz.local),
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'firdaws_optional_salawat',
              'تذكيرات اختيارية',
              channelDescription: 'تذكير اختياري بالصلاة على النبي ﷺ',
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
              playSound: false,
            ),
            iOS: DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: false,
              presentSound: false,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: salawatNotificationPayload,
        );
      }
      return ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.scheduled,
        count: bounded.length,
        limited: limited,
      );
    } catch (error) {
      debugPrint('Optional salawat scheduling failed: $error');
      await cancelSalawatReminderNotifications();
      return const ReminderNotificationScheduleResult(
        ReminderNotificationScheduleStatus.failed,
      );
    }
  }
}
