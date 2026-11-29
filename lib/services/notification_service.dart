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

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;
  bool _tzConfigured = false;
  Future<void> _prayerScheduleQueue = Future<void>.value();
  static const String salawatNotificationPayload = 'firdaws:salawat';
  static const String khatmaReminderPayload = 'firdaws:quran_khatma';
  static const int khatmaReminderNotificationId = 5000;
  static const int prayerNotificationIdStart = 1;
  static const int prayerNotificationIdCapacity = 10;
  static const int preAdhanNotificationIdOffset = 100;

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
  /// continue to use IDs 1..10 and pre-adhan IDs 101..110.
  static const int reminderNotificationIdBase = 3000;
  static const int reminderNotificationIdCapacity = 400;
  static const int iosPendingNotificationLimit = 64;
  static const int iosSalawatNotificationLimit = 40;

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

    final targetMillis =
        overrideOffsetMillis ?? DateTime.now().timeZoneOffset.inMilliseconds;
    final sysName = DateTime.now().timeZoneName.toLowerCase();

    // أولوية لبعض المناطق العربية والإسلامية الشهيرة حسب الإزاحة
    const preferredByHours = <int, List<String>>{
      2: ['Africa/Cairo', 'Asia/Jerusalem', 'Asia/Amman', 'Asia/Beirut'],
      3: [
        'Asia/Riyadh',
        'Asia/Kuwait',
        'Asia/Qatar',
        'Asia/Baghdad',
        'Europe/Istanbul'
      ],
      4: ['Asia/Dubai', 'Asia/Muscat'],
      1: ['Africa/Casablanca', 'Africa/Tunis', 'Africa/Algiers'],
      0: ['Europe/London', 'UTC'],
    };

    final hours = (targetMillis / 3600000).round();
    final preferred = preferredByHours[hours];
    if (preferred != null) {
      for (final name in preferred) {
        final loc = tz.timeZoneDatabase.locations[name];
        if (loc != null && loc.currentTimeZone.offset == targetMillis) {
          tz.setLocalLocation(loc);
          return;
        }
      }
    }

    // مطابقة عامة على أي منطقة زمنية تطابق الإزاحة والاسم
    tz.Location? firstMatch;
    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.currentTimeZone.offset == targetMillis) {
        firstMatch ??= loc;
        if (loc.name.toLowerCase().contains(sysName) ||
            loc.currentTimeZone.abbreviation.toLowerCase() == sysName) {
          tz.setLocalLocation(loc);
          return;
        }
      }
    }
    if (firstMatch != null) {
      tz.setLocalLocation(firstMatch);
    }
  }

  Future<void> initialize() async {
    if (_isInitialized) return;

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

  /// جدولة صلوات اليوم والغد بالكامل مع منبه الأذان المتواصل بصوت المؤذن المختار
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
      if (!kIsWeb) {
        try {
          // Do not erase unrelated reminders (including this feature's IDs).
          for (final id in <int>[
            ...List<int>.generate(
              prayerNotificationIdCapacity,
              (i) => i + prayerNotificationIdStart,
            ),
            ...List<int>.generate(
              prayerNotificationIdCapacity,
              (i) =>
                  i + prayerNotificationIdStart + preAdhanNotificationIdOffset,
            ),
          ]) {
            await flutterLocalNotificationsPlugin.cancel(id);
          }
        } catch (_) {}
      }

      if (!hasConfirmedLocation) {
        await FirdawsNativeService().schedulePrayerAlarms(
          const <Map<String, dynamic>>[],
        );
        return;
      }

      final now = DateTime.now();
      final nativeAlarms = <Map<String, dynamic>>[];

      Future<void> addPrayerAlarm(int id, String prayerKey, String prayerName,
          DateTime prayerTime) async {
        if (!prayerTime.isAfter(now)) return;

        if (preAdhanReminder) {
          final reminderTime = prayerTime.subtract(
            Duration(minutes: preAdhanReminderMinutes.clamp(5, 60)),
          );
          if (reminderTime.isAfter(now)) {
            await _schedulePreAdhanReminder(
              id: id + preAdhanNotificationIdOffset,
              prayerName: prayerName,
              scheduledTime: reminderTime,
              minutesBefore: preAdhanReminderMinutes.clamp(5, 60),
            );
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
          await _scheduleSingleAdhanNotificationFallback(
            id: id,
            title: prayerName,
            scheduledTime: prayerTime,
            rawSoundName: voice.rawResourceName,
            vibrationOnly: vibrationOnly,
          );
        }
      }

      final todayTimes = <int, ({String key, String name, DateTime time})>{
        1: (key: 'fajr', name: 'صلاة الفجر', time: prayers.prayerTimes.fajr),
        2: (key: 'dhuhr', name: 'صلاة الظهر', time: prayers.prayerTimes.dhuhr),
        3: (key: 'asr', name: 'صلاة العصر', time: prayers.prayerTimes.asr),
        4: (
          key: 'maghrib',
          name: 'صلاة المغرب',
          time: prayers.prayerTimes.maghrib
        ),
        5: (key: 'isha', name: 'صلاة العشاء', time: prayers.prayerTimes.isha),
      };

      for (final entry in todayTimes.entries) {
        await addPrayerAlarm(
          entry.key,
          entry.value.key,
          entry.value.name,
          entry.value.time,
        );
      }

      // جدولة صلوات الغد الخمس كاملة لضمان استمرار الأذان حتى لو لم يفتح المستخدم التطبيق غداً
      if (latitude != null &&
          longitude != null &&
          method != null &&
          madhab != null) {
        final tomorrowPrayers = AdvancedPrayerTimes.calculateForDate(
          date: LocationClock.nextCalendarDay(LocationClock.now()),
          latitude: latitude,
          longitude: longitude,
          method: method,
          madhab: madhab,
          offsets: offsets,
        );
        final tmrTimes = <int, ({String key, String name, DateTime time})>{
          6: (
            key: 'fajr',
            name: 'صلاة الفجر',
            time: tomorrowPrayers.prayerTimes.fajr
          ),
          7: (
            key: 'dhuhr',
            name: 'صلاة الظهر',
            time: tomorrowPrayers.prayerTimes.dhuhr
          ),
          8: (
            key: 'asr',
            name: 'صلاة العصر',
            time: tomorrowPrayers.prayerTimes.asr
          ),
          9: (
            key: 'maghrib',
            name: 'صلاة المغرب',
            time: tomorrowPrayers.prayerTimes.maghrib
          ),
          10: (
            key: 'isha',
            name: 'صلاة العشاء',
            time: tomorrowPrayers.prayerTimes.isha
          ),
        };
        for (final entry in tmrTimes.entries) {
          await addPrayerAlarm(
            entry.key,
            entry.value.key,
            entry.value.name,
            entry.value.time,
          );
        }
      } else if (!prayers.prayerTimes.fajr.isAfter(now) &&
          prayers.tomorrowFajr.isAfter(now)) {
        await addPrayerAlarm(6, 'fajr', 'صلاة الفجر', prayers.tomorrowFajr);
      }

      // جدولة المنبه الحقيقي المتواصل على مستوى النظام (AdhanAlarmScheduler -> AlarmClock)
      await FirdawsNativeService().schedulePrayerAlarms(nativeAlarms);
    } catch (e) {
      debugPrint('Error scheduling prayers: $e');
    }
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
    configureLocalTimezone();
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
