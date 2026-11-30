package com.islamic.app.islamic_prayer_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

object AdhanAlarmScheduler {
    private const val PREFS_NAME = "firdaws_adhan_scheduler_prefs"
    private const val KEY_ALARMS_JSON = "saved_prayer_alarms_json"
    private const val KEY_LAST_PLACED_COUNT = "last_placed_prayer_alarm_count"
    private const val KEY_LAST_PLACED_EXACT_COUNT = "last_placed_prayer_alarm_exact_count"
    private const val KEY_LAST_PLACED_INEXACT_COUNT = "last_placed_prayer_alarm_inexact_count"
    private const val MAX_ALARMS = 35
    private const val LEGACY_ALARM_REQUEST_CODE_START = 101
    private const val LEGACY_SHOW_REQUEST_CODE_START = 501
    private const val LEGACY_ALARM_CAPACITY = 35
    private const val TEST_ALARM_REQUEST_CODE = 15001

    private data class ScheduledAlarm(
        val alarmId: Int,
        val triggerAtMillis: Long,
        val voiceId: String,
        val prayerName: String,
        val mode: String,
        val volumePercent: Int,
        val inputOrder: Int
    )

    private data class PlacementSummary(
        val storedFutureCount: Int,
        val lastPlacedCount: Int,
        val lastPlacedExactCount: Int,
        val lastPlacedInexactCount: Int,
    ) {
        fun toMap(): Map<String, Any> = mapOf(
            "scheduledCount" to storedFutureCount,
            "storedFutureCount" to storedFutureCount,
            "lastPlacedCount" to lastPlacedCount,
            "lastPlacedExactCount" to lastPlacedExactCount,
            "lastPlacedInexactCount" to lastPlacedInexactCount,
            "lastPlacementExact" to
                (lastPlacedCount > 0 &&
                    storedFutureCount == lastPlacedCount &&
                    lastPlacedExactCount == lastPlacedCount),
            "lastPlacementUsesInexactFallback" to (lastPlacedInexactCount > 0),
        )
    }

    fun saveAndSchedule(context: Context, alarms: List<Map<String, Any>>): Map<String, Any> {
        val preferences = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val oldJson = preferences.getString(KEY_ALARMS_JSON, null)
        val previous = oldJson?.let(::parseAlarms).orEmpty()
        cancelAlarmIntents(context, previous)
        cancelLegacyAlarmIntents(context)

        val parsed = alarms.mapIndexedNotNull { index, alarm ->
            val triggerMillis = (alarm["triggerAtMillis"] as? Number)?.toLong() ?: return@mapIndexedNotNull null
            ScheduledAlarm(
                alarmId = ((alarm["alarmId"] as? Number)?.toLong()
                    ?.coerceIn(Int.MIN_VALUE.toLong(), Int.MAX_VALUE.toLong())
                    ?.toInt()) ?: (100_000 + index),
                triggerAtMillis = triggerMillis,
                voiceId = alarm["voiceId"] as? String ?: "madinah",
                prayerName = alarm["prayerName"] as? String ?: "صلاة الفرض",
                mode = alarm["mode"] as? String ?: "adhan",
                volumePercent = ((alarm["volumePercent"] as? Number)?.toInt() ?: 100)
                    .coerceIn(0, 100),
                inputOrder = index
            )
        }
        val normalized = normalizeAlarms(parsed)
        preferences.edit()
            .putString(KEY_ALARMS_JSON, encodeAlarms(normalized).toString())
            .apply()

        return placeAlarms(context, normalized).toMap()
    }

    fun scheduleTestAlarm(
        context: Context,
        voiceId: String,
        prayerName: String,
        mode: String,
        volumePercent: Int,
    ): Boolean {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val triggerMillis = System.currentTimeMillis() + 60_000L
        val receiverIntent = Intent(context, AdhanAlarmReceiver::class.java).apply {
            putExtra(AdhanPlaybackService.EXTRA_VOICE_ID, voiceId)
            putExtra(AdhanPlaybackService.EXTRA_PRAYER_NAME, prayerName)
            putExtra(AdhanPlaybackService.EXTRA_MODE, mode)
            putExtra(
                AdhanPlaybackService.EXTRA_VOLUME_PERCENT,
                volumePercent.coerceIn(0, 100),
            )
        }
        val receiverPendingIntent = PendingIntent.getBroadcast(
            context,
            TEST_ALARM_REQUEST_CODE,
            receiverIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val showIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("open_adhan_alarm", true)
            putExtra("voice_id", voiceId)
            putExtra("prayer_name", prayerName)
            putExtra("volume_percent", volumePercent.coerceIn(0, 100))
        }
        val showPendingIntent = PendingIntent.getActivity(
            context,
            TEST_ALARM_REQUEST_CODE + 1,
            showIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        return try {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                alarmManager.canScheduleExactAlarms()
            ) {
                alarmManager.setAlarmClock(
                    AlarmManager.AlarmClockInfo(triggerMillis, showPendingIntent),
                    receiverPendingIntent,
                )
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    triggerMillis,
                    receiverPendingIntent,
                )
            } else {
                alarmManager.set(AlarmManager.RTC_WAKEUP, triggerMillis, receiverPendingIntent)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    fun cancelTestAlarm(context: Context): Boolean {
        return try {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent(context, AdhanAlarmReceiver::class.java)
            val pendingIntent = PendingIntent.getBroadcast(
                context,
                TEST_ALARM_REQUEST_CODE,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            alarmManager.cancel(pendingIntent)
            pendingIntent.cancel()
            true
        } catch (_: Exception) {
            false
        }
    }

    fun rescheduleFromStorage(context: Context): Map<String, Any> {
        val preferences = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val rawJson = preferences.getString(KEY_ALARMS_JSON, null)
        val alarms = normalizeAlarms(rawJson?.let { parseAlarms(it) }.orEmpty())
        cancelAlarmIntents(context, alarms)
        cancelLegacyAlarmIntents(context)
        preferences.edit()
            .putString(KEY_ALARMS_JSON, encodeAlarms(alarms).toString())
            .apply()
        return placeAlarms(context, alarms).toMap()
    }

    fun getPlacementDiagnostics(context: Context): Map<String, Any> {
        val preferences = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val rawJson = preferences.getString(KEY_ALARMS_JSON, null)
        val storedFutureCount = normalizeAlarms(
            rawJson?.let { parseAlarms(it) }.orEmpty(),
        ).count { it.triggerAtMillis > System.currentTimeMillis() }
        return PlacementSummary(
            storedFutureCount = storedFutureCount,
            lastPlacedCount = preferences.getInt(KEY_LAST_PLACED_COUNT, 0),
            lastPlacedExactCount = preferences.getInt(KEY_LAST_PLACED_EXACT_COUNT, 0),
            lastPlacedInexactCount = preferences.getInt(KEY_LAST_PLACED_INEXACT_COUNT, 0),
        ).toMap()
    }

    private fun placeAlarms(
        context: Context,
        alarms: List<ScheduledAlarm>,
    ): PlacementSummary {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val now = System.currentTimeMillis()
        val storedFutureCount = alarms.count { it.triggerAtMillis > now }
        var exactCount = 0
        var inexactCount = 0

        for (alarm in alarms) {
            val triggerMillis = alarm.triggerAtMillis
            if (triggerMillis <= now) continue

            val voiceId = alarm.voiceId
            val prayerName = alarm.prayerName
            val receiverIntent = Intent(context, AdhanAlarmReceiver::class.java).apply {
                putExtra(AdhanPlaybackService.EXTRA_VOICE_ID, voiceId)
                putExtra(AdhanPlaybackService.EXTRA_PRAYER_NAME, prayerName)
                putExtra(AdhanPlaybackService.EXTRA_MODE, alarm.mode)
                putExtra(AdhanPlaybackService.EXTRA_VOLUME_PERCENT, alarm.volumePercent)
            }
            val receiverPendingIntent = PendingIntent.getBroadcast(
                context,
                alarm.alarmId,
                receiverIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val showIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("open_adhan_alarm", alarm.mode != "vibrationOnly")
                putExtra("voice_id", voiceId)
                putExtra("prayer_name", prayerName)
                putExtra("volume_percent", alarm.volumePercent)
            }
            val showPendingIntent = PendingIntent.getActivity(
                context,
                alarm.alarmId,
                showIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            var exactPlacement = false
            var placed = false
            try {
                val canScheduleExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                    alarmManager.canScheduleExactAlarms()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP && canScheduleExact) {
                    alarmManager.setAlarmClock(
                        AlarmManager.AlarmClockInfo(triggerMillis, showPendingIntent),
                        receiverPendingIntent,
                    )
                    placed = true
                    exactPlacement = true
                }
            } catch (_: Exception) {}

            if (!placed) {
                try {
                    val canScheduleExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                        alarmManager.canScheduleExactAlarms()
                    if (canScheduleExact) {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            alarmManager.setExactAndAllowWhileIdle(
                                AlarmManager.RTC_WAKEUP,
                                triggerMillis,
                                receiverPendingIntent,
                            )
                        } else {
                            alarmManager.setExact(
                                AlarmManager.RTC_WAKEUP,
                                triggerMillis,
                                receiverPendingIntent,
                            )
                        }
                        placed = true
                        exactPlacement = true
                    }
                } catch (_: Exception) {}
            }

            if (!placed) {
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        alarmManager.setAndAllowWhileIdle(
                            AlarmManager.RTC_WAKEUP,
                            triggerMillis,
                            receiverPendingIntent,
                        )
                    } else {
                        alarmManager.set(
                            AlarmManager.RTC_WAKEUP,
                            triggerMillis,
                            receiverPendingIntent,
                        )
                    }
                    placed = true
                } catch (_: Exception) {}
            }

            if (placed) {
                if (exactPlacement) exactCount++ else inexactCount++
            } else {
                alarmManager.cancel(receiverPendingIntent)
                receiverPendingIntent.cancel()
                showPendingIntent.cancel()
            }
        }

        val summary = PlacementSummary(
            storedFutureCount = storedFutureCount,
            lastPlacedCount = exactCount + inexactCount,
            lastPlacedExactCount = exactCount,
            lastPlacedInexactCount = inexactCount,
        )
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putInt(KEY_LAST_PLACED_COUNT, summary.lastPlacedCount)
            .putInt(KEY_LAST_PLACED_EXACT_COUNT, summary.lastPlacedExactCount)
            .putInt(KEY_LAST_PLACED_INEXACT_COUNT, summary.lastPlacedInexactCount)
            .apply()
        return summary
    }

    private fun cancelAlarmIntents(context: Context, alarms: List<ScheduledAlarm>) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (alarm in alarms) {
            val receiver = Intent(context, AdhanAlarmReceiver::class.java)
            val receiverPendingIntent = PendingIntent.getBroadcast(
                context,
                alarm.alarmId,
                receiver,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            alarmManager.cancel(receiverPendingIntent)
            receiverPendingIntent.cancel()

            val show = Intent(context, MainActivity::class.java)
            val showPendingIntent = PendingIntent.getActivity(
                context,
                alarm.alarmId,
                show,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            showPendingIntent.cancel()
        }
    }

    private fun cancelLegacyAlarmIntents(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (index in 0 until LEGACY_ALARM_CAPACITY) {
            val receiver = Intent(context, AdhanAlarmReceiver::class.java)
            val receiverPendingIntent = PendingIntent.getBroadcast(
                context,
                LEGACY_ALARM_REQUEST_CODE_START + index,
                receiver,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            alarmManager.cancel(receiverPendingIntent)
            receiverPendingIntent.cancel()

            val show = Intent(context, MainActivity::class.java)
            val showPendingIntent = PendingIntent.getActivity(
                context,
                LEGACY_SHOW_REQUEST_CODE_START + index,
                show,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            showPendingIntent.cancel()
        }
    }

    private fun normalizeAlarms(alarms: List<ScheduledAlarm>): List<ScheduledAlarm> {
        val ordered = alarms.sortedWith(
            compareBy<ScheduledAlarm> { it.triggerAtMillis }.thenBy { it.inputOrder }
        )
        val seenIds = HashSet<Int>()
        return ordered.filter { alarm ->
            seenIds.add(alarm.alarmId)
        }.take(MAX_ALARMS)
    }

    private fun parseAlarms(rawJson: String): List<ScheduledAlarm> {
        return try {
            val arr = JSONArray(rawJson)
            (0 until arr.length()).mapNotNull { index ->
                val obj = arr.getJSONObject(index)
                val triggerMillis = obj.optLong("triggerAtMillis", 0L)
                if (triggerMillis <= 0L) {
                    null
                } else {
                    ScheduledAlarm(
                        alarmId = obj.optInt("alarmId", 100_000 + index),
                        triggerAtMillis = triggerMillis,
                        voiceId = obj.optString("voiceId", "madinah"),
                        prayerName = obj.optString("prayerName", "صلاة الفرض"),
                        mode = obj.optString("mode", "adhan"),
                        volumePercent = obj.optInt("volumePercent", 100).coerceIn(0, 100),
                        inputOrder = index
                    )
                }
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun encodeAlarms(alarms: List<ScheduledAlarm>): JSONArray = JSONArray().apply {
        alarms.forEach { alarm ->
            put(JSONObject().apply {
                put("alarmId", alarm.alarmId)
                put("triggerAtMillis", alarm.triggerAtMillis)
                put("voiceId", alarm.voiceId)
                put("prayerName", alarm.prayerName)
                put("mode", alarm.mode)
                put("volumePercent", alarm.volumePercent)
            })
        }
    }
}
