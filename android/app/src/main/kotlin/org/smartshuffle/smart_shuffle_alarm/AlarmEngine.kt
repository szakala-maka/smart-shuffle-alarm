package org.smartshuffle.smart_shuffle_alarm

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

/** All state transitions are serialized in this process and committed before OS side effects. */
internal object AlarmEngine {
    const val CHANNEL = "org.smartshuffle/alarm"
    const val ACTION_FIRE = "org.smartshuffle.alarm.FIRE"
    const val ACTION_SNOOZE = "org.smartshuffle.alarm.SNOOZE"
    const val ACTION_DISMISS = "org.smartshuffle.alarm.DISMISS"
    const val ACTION_REFRESH = "org.smartshuffle.alarm.REFRESH"
    const val NOTIFICATION_CHANNEL = "ringing_alarms_v1"

    private fun store(context: Context) = NativePlanStore(context.applicationContext)
    private fun manager(context: Context) = context.getSystemService(AlarmManager::class.java)
    private fun now() = System.currentTimeMillis()
    private fun id(entry: JSONObject) = entry.getString("alarmId")
    private fun key(entry: JSONObject) = entry.getString("id")

    @Synchronized
    fun schedule(context: Context, arguments: Map<*, *>): Map<String, Any?> {
        val state = store(context).read()
        val accepted = NativeStateRevision.publish(state, arguments) {
            require(arguments["entries"] is List<*> && arguments["alarms"] is List<*>) {
                "schedule requires entries and alarms arrays (complete snapshot including disabled definitions)"
            }
            val supplied = (arguments["entries"] as List<*>).map {
                normalizeEntry(JSONObject(it as? Map<*, *> ?: error("Invalid entry")))
            }
            require(supplied.map(::key).distinct().size == supplied.size) { "Duplicate occurrence id" }
            val alarms = (arguments["alarms"] as List<*>).map {
                val definition = JSONObject(it as? Map<*, *> ?: error("Invalid alarm definition"))
                val alarmId = definition.optString("id").ifBlank { definition.optString("alarmId") }
                require(alarmId.isNotBlank()) { "Alarm definition requires id" }
                val template = supplied.firstOrNull { entry -> id(entry) == alarmId }?.copyJson()
                    ?: definition.copyJson().put("id", "template:$alarmId").put("alarmId", alarmId)
                        .put("fireAtMs", now())
                // Definitions retain the authoritative recurrence/timezone policy.
                for (field in listOf("recurrence", "label", "soundUris", "snoozeMinutes", "vibration", "snoozeSoundUris", "selectionProgram")) {
                    if (definition.has(field)) template.put(field, definition.get(field))
                }
                NativeAlarmTimeline.applyDefinition(template, definition)
                definition.put("id", alarmId).put("template", normalizeEntry(template))
            }
            require(alarms.map { it.getString("id") }.distinct().size == alarms.size) { "Duplicate alarm id" }
            val defined = alarms.map { it.getString("id") }.toSet()
            val enabled = alarms.filter { it.optBoolean("enabled", true) }.map { it.getString("id") }.toSet()
            require(supplied.all { id(it) in enabled }) { "Every entry requires an enabled alarm definition" }
            NativeAlarmTimeline.migrateConsumedDays(state)
            // Persist one program per alarm, rather than duplicating the full tape
            // in every pending occurrence. Unchanged reconciliation keeps counters.
            val previousPrograms = state.optJSONObject("programs") ?: JSONObject()
            val programs = JSONObject()
            for (definition in alarms) {
                val alarmId = definition.getString("id")
                val template = definition.getJSONObject("template")
                val incoming = template.optJSONObject("selectionProgram")
                val previous = previousPrograms.optJSONObject(alarmId)
                if (incoming != null) {
                    NativeAlarmTimeline.applyProgramPolicy(incoming, definition)
                    programs.put(alarmId, NativeSelectionProgram.reconcile(previous, incoming))
                } else if (previous != null && !definition.optBoolean("enabled", true)) {
                    // Disabled consumed one-shots may still have native snoozes.
                    programs.put(alarmId, previous)
                }
                definition.remove("selectionProgram")
                template.remove("selectionProgram")
            }
            for (entry in supplied) {
                entry.remove("selectionProgram")
                NativeAlarmTimeline.applyDefinition(entry, alarms.first { it.getString("id") == id(entry) })
            }
            state.put("programs", programs)
            // A Dart refresh must not overwrite an in-flight native snooze or restart an active occurrence.
            val snoozes = state.array("pending").objects()
                .filter { it.optBoolean("isSnooze") && id(it) in defined }
            val regular = supplied.filter {
                !it.optBoolean("isSnooze") && !NativeAlarmTimeline.isProtected(state, it)
            }.groupBy(::id).values.flatMap { entries -> entries.sortedBy { it.getLong("fireAtMs") }.take(NativeAlarmTimeline.HORIZON) }
            state.put("pending", jsonArray(regular + snoozes)).put("alarms", jsonArray(alarms))
            maintain(state, "schedule")
        }
        if (!accepted) return status(context) + ("scheduleConflict" to true)
        store(context).write(state, allowEmptyLockedPlan = true)
        arm(context, state, force = false)
        return status(context)
    }

    private fun normalizeEntry(entry: JSONObject): JSONObject {
        require(entry.optString("id").isNotBlank() && entry.optString("alarmId").isNotBlank()) {
            "Entry id and alarmId are required"
        }
        require(entry.has("fireAtMs") && entry.getLong("fireAtMs") > 0) { "fireAtMs must be positive" }
        val snooze = entry.nullableInt("snoozeMinutes")
        require(snooze == null || snooze in 1..1440) { "snoozeMinutes must be null or 1..1440" }
        val recurrence = entry.optJSONObject("recurrence")
        if (recurrence != null) {
            require(recurrence.getInt("hour") in 0..23 && recurrence.getInt("minute") in 0..59)
            require((0 until recurrence.array("weekdays").length()).all {
                recurrence.array("weekdays").getInt(it) in 1..7
            })
            zone(recurrence) // Validate before committing any replacement.
            recurrence.optString("oneShotDate").takeIf { it.isNotBlank() && it != "null" }?.let {
                LocalDate.parse(it.take(10))
            }
        }
        require((0 until entry.array("soundUris").length()).all { entry.array("soundUris").opt(it) is String })
        require((0 until entry.array("snoozeSoundUris").length()).all {
            val chain = entry.array("snoozeSoundUris").optJSONArray(it) ?: return@all false
            (0 until chain.length()).all { index -> chain.opt(index) is String }
        }) { "snoozeSoundUris must contain string arrays" }
        entry.optJSONObject("selectionProgram")?.let(NativeSelectionProgram::validate)
        entry.put("soundUris", entry.array("soundUris"))
            .put("snoozeSoundUris", entry.array("snoozeSoundUris"))
            .put("snoozeMinutes", snooze ?: JSONObject.NULL)
            .put("vibration", entry.optBoolean("vibration", true))
        if (!entry.has("localDate") && recurrence != null) {
            entry.put("localDate", Instant.ofEpochMilli(entry.getLong("fireAtMs"))
                .atZone(zone(recurrence)).toLocalDate().toString())
        }
        return entry
    }

    private fun zone(recurrence: JSONObject): ZoneId = NativeAlarmTimeline.zone(recurrence)

    private fun addEvent(
        state: JSONObject, entry: JSONObject, type: String, uri: String? = null,
        actionRequestedAtMs: Long? = null
    ) {
        val event = JSONObject().put("id", UUID.randomUUID().toString())
            .put("alarmId", id(entry)).put("occurrenceId", entry.optString("originId", key(entry)))
            .put("type", type).put("atMs", now())
            .put("isSnooze", entry.optBoolean("isSnooze", false))
            .put("snoozeCursor", entry.optInt("snoozeCursor", 0))
        if (uri != null) event.put("soundUri", uri)
        if (actionRequestedAtMs != null) event.put("actionRequestedAtMs", actionRequestedAtMs)
        if (type == "ring" || type == "fallback") {
            NativeSelectionProgram.attachRetainedState(event, state.optJSONObject("programs")?.optJSONObject(id(entry)))
        }
        for (name in listOf("programId", "programIndex", "programCursor", "activation",
            "selectedSoundId", "actualSoundId", "shuffleState", "programExhausted", "selectionDayKey")) {
            if (entry.has(name)) event.put(name, entry.get(name))
        }
        state.array("events").put(event).also { state.put("events", it) }
    }

    private fun consume(state: JSONObject, entry: JSONObject) = NativeAlarmTimeline.consume(state, entry)

    private fun maintain(state: JSONObject, reason: String) {
        NativeAlarmTimeline.maintain(state, reason, now(), ZoneId.systemDefault()) { entry ->
            addEvent(state, entry, "missed")
        }
    }

    @Synchronized
    fun reconcile(context: Context, reason: String, force: Boolean = true): Boolean {
        val state = store(context).read()
        val before = NativeStateRevision.snapshot(state)
        maintain(state, reason)
        NativeStateRevision.advanceIfChanged(state, before)
        store(context).write(state)
        arm(context, state, force)
        return state.array("active").length() > 0
    }

    @Synchronized
    fun fire(context: Context, alarmId: String, occurrenceId: String): Boolean {
        val state = store(context).read()
        val before = NativeStateRevision.snapshot(state)
        val pending = state.array("pending").objects().toMutableList()
        val entry = pending.firstOrNull { id(it) == alarmId && key(it) == occurrenceId }
            ?: return state.array("active").length() > 0
        // Ignore stale PendingIntents from an edit or a backwards clock adjustment.
        if (entry.getLong("fireAtMs") > now() + 1000) {
            arm(context, state, force = true)
            return state.array("active").length() > 0
        }
        pending.remove(entry)
        consume(state, entry)
        val active = state.array("active").objects().toMutableList()
        active.add(entry)
        state.put("pending", jsonArray(pending)).put("active", jsonArray(active))
        maintain(state, "fire")
        NativeStateRevision.advanceIfChanged(state, before)
        store(context).write(state)
        arm(context, state, force = false)
        return true
    }

    @Synchronized
    fun action(
        context: Context, alarmId: String, snooze: Boolean,
        // The default is evaluated by the caller before entering this method's monitor.
        // Keep intent time separate from journal time after store/program processing.
        actionRequestedAtMs: Long = now()
    ): Boolean {
        val state = store(context).read()
        val before = NativeStateRevision.snapshot(state)
        val active = state.array("active").objects().toMutableList()
        val entry = active.firstOrNull { id(it) == alarmId } ?: return false
        val minutes = entry.nullableInt("snoozeMinutes")
        if (snooze && minutes == null) return false
        active.remove(entry)
        if (snooze) {
            val next = entry.copyJson().put("id", "snooze:${UUID.randomUUID()}")
                .put("originId", entry.optString("originId", key(entry)))
                .put("fireAtMs", now() + minutes!!.toLong() * 60_000L).put("isSnooze", true)
            val cursor = entry.optInt("snoozeCursor", 0)
            val choices = entry.array("snoozeSoundUris")
            if (state.optJSONObject("programs")?.optJSONObject(alarmId) == null && choices.length() > 0) {
                next.put("soundUris", choices.getJSONArray(cursor % choices.length()))
            }
            next.put("snoozeCursor", cursor + 1)
            next.remove("ringLogged")
            next.remove("playedUri")
            next.remove("selectionApplied")
            next.remove("fallbackLoggedUri")
            clearSelectionSnapshot(next)
            state.array("pending").put(next).also { state.put("pending", it) }
        }
        state.optJSONObject("programs")?.optJSONObject(alarmId)?.let { runtime ->
            if (!snooze) NativeSelectionProgram.advance(runtime, "dismiss", now())
            NativeSelectionProgram.attach(entry, runtime)
        }
        addEvent(state, entry, if (snooze) "snooze" else "dismiss",
            entry.optString("playedUri").ifBlank { null }, actionRequestedAtMs)
        state.put("active", jsonArray(active))
        maintain(state, "action")
        NativeStateRevision.advanceIfChanged(state, before)
        store(context).write(state)
        arm(context, state, force = false)
        return true
    }

    @Synchronized
    fun active(context: Context): JSONObject? = store(context).read().array("active").optJSONObject(0)

    /** Read-only widget snapshot under the same lock as alarm transitions; no reconciliation. */
    @Synchronized
    fun widgetSnapshot(context: Context): JSONObject = store(context).read()

    /** Prepare only the alarm actually about to play; queued alarms must not count early. */
    @Synchronized
    fun playbackEntry(context: Context): JSONObject? {
        val state = store(context).read()
        val before = NativeStateRevision.snapshot(state)
        val entry = state.array("active").optJSONObject(0) ?: return null
        if (!entry.optBoolean("selectionApplied")) {
            state.optJSONObject("programs")?.optJSONObject(id(entry))?.let { runtime ->
                NativeSelectionProgram.advance(runtime, if (entry.optBoolean("isSnooze")) "snooze" else "ring", now())
                NativeSelectionProgram.attach(entry, runtime)
            }
            entry.put("selectionApplied", true)
            NativeStateRevision.advanceIfChanged(state, before)
            store(context).write(state)
        }
        return entry
    }

    private fun clearSelectionSnapshot(entry: JSONObject) = NativeAlarmTimeline.clearSelectionSnapshot(entry)

    @Synchronized
    fun manual(context: Context, alarmId: String): Boolean {
        val state = store(context).read()
        val before = NativeStateRevision.snapshot(state)
        val runtime = state.optJSONObject("programs")?.optJSONObject(alarmId) ?: return false
        NativeSelectionProgram.advance(runtime, "manual", now())
        val entry = JSONObject().put("id", "manual:${UUID.randomUUID()}").put("alarmId", alarmId)
        NativeSelectionProgram.attach(entry, runtime)
        addEvent(state, entry, "manual")
        NativeStateRevision.advanceIfChanged(state, before)
        store(context).write(state)
        return true
    }

    @Synchronized
    fun soundCandidates(context: Context, entry: JSONObject): List<String> {
        val next = store(context).read().array("pending").objects()
            .filter { id(it) == id(entry) && !it.optBoolean("isSnooze") }
            .minByOrNull { it.getLong("fireAtMs") }
        return (entry.array("soundUris").strings() + (next?.array("soundUris")?.strings() ?: emptyList()))
            .distinct()
    }

    @Synchronized
    fun playbackStarted(context: Context, occurrenceId: String, uri: String, fallback: Boolean) {
        val state = store(context).read()
        val before = NativeStateRevision.snapshot(state)
        val entry = state.array("active").objects().firstOrNull { key(it) == occurrenceId } ?: return
        entry.put("playedUri", uri)
        // Preserve the consumed bag, but expose the actual successful sound.
        val runtime = state.optJSONObject("programs")?.optJSONObject(id(entry))
        NativeSelectionProgram.recordPlayback(entry, runtime, uri)
        if (!entry.optBoolean("ringLogged")) {
            addEvent(state, entry, "ring", uri)
            entry.put("ringLogged", true)
        }
        if (fallback && entry.optString("fallbackLoggedUri") != uri) {
            addEvent(state, entry, "fallback", uri)
            entry.put("fallbackLoggedUri", uri)
        }
        NativeStateRevision.advanceIfChanged(state, before)
        store(context).write(state)
    }

    @Synchronized
    fun events(context: Context): Any? = codecValue(store(context).read().array("events"))

    @Synchronized
    fun ackEvents(context: Context, ids: Set<String>) {
        val state = store(context).read()
        state.put("events", jsonArray(state.array("events").objects().filter { it.getString("id") !in ids }))
        store(context).write(state)
    }

    private fun pendingIntent(context: Context, alarmId: String, occurrenceId: String): PendingIntent =
        PendingIntent.getBroadcast(context, 0,
            Intent(context, AlarmReceiver::class.java).setAction(ACTION_FIRE)
                .setData(Uri.Builder().scheme("smartshuffle").authority("alarm").appendPath(alarmId).build())
                .putExtra("alarmId", alarmId).putExtra("occurrenceId", occurrenceId),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    private fun arm(context: Context, state: JSONObject, force: Boolean) {
        val old = state.optJSONObject("osSchedules") ?: JSONObject()
        val next = state.array("pending").objects().groupBy(::id)
            .mapValues { (_, entries) -> entries.minBy { it.getLong("fireAtMs") } }
        val schedules = JSONObject()
        val errors = JSONArray()
        for (alarmId in old.keys().asSequence().toList()) {
            if (alarmId !in next) {
                val operation = pendingIntent(context, alarmId, "")
                manager(context).cancel(operation)
                operation.cancel()
            }
        }
        for ((alarmId, entry) in next) {
            val signature = "${key(entry)}:${entry.getLong("fireAtMs")}"
            try {
                if (force || old.optString(alarmId) != signature) {
                    val show = PendingIntent.getActivity(context, 0,
                        Intent(context, MainActivity::class.java).setAction("org.smartshuffle.alarm.SHOW")
                            .setData(Uri.Builder().scheme("smartshuffle").authority("show").appendPath(alarmId).build()),
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                    manager(context).setAlarmClock(AlarmManager.AlarmClockInfo(entry.getLong("fireAtMs"), show),
                        pendingIntent(context, alarmId, key(entry)))
                }
                schedules.put(alarmId, signature)
            } catch (error: SecurityException) {
                errors.put(JSONObject().put("alarmId", alarmId).put("error", "exact_alarm_permission_denied"))
            } catch (error: RuntimeException) {
                errors.put(JSONObject().put("alarmId", alarmId).put("error", error.javaClass.simpleName))
            }
        }
        state.put("osSchedules", schedules).put("schedulingErrors", errors)
            .put("osScheduleBootCount", AlarmWidgetProvider.bootCount(context))
        store(context).write(state)
    }

    @Synchronized
    fun status(context: Context): Map<String, Any?> {
        val planStore = store(context)
        val state = planStore.read()
        val notifications = context.getSystemService(NotificationManager::class.java)
        val exact = Build.VERSION.SDK_INT < 31 || manager(context).canScheduleExactAlarms()
        val notificationPermission = Build.VERSION.SDK_INT < 33 ||
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        val channel = notifications.getNotificationChannel(NOTIFICATION_CHANNEL)
        val channelEnabled = channel == null || channel.importance != NotificationManager.IMPORTANCE_NONE
        val fullScreen = Build.VERSION.SDK_INT < 34 || notifications.canUseFullScreenIntent()
        return mapOf(
            "platform" to "android", "exactAlarms" to exact,
            "exactAlarmPermission" to if (Build.VERSION.SDK_INT >= 33) "use_exact_alarm"
                else if (Build.VERSION.SDK_INT >= 31) "schedule_exact_alarm" else "not_required",
            "nativeRevision" to NativeStateRevision.current(state),
            "notifications" to (notificationPermission && notifications.areNotificationsEnabled() && channelEnabled),
            "notificationPermission" to notificationPermission, "notificationChannelEnabled" to channelEnabled,
            "fullScreenIntent" to fullScreen,
            "batteryOptimizationExempt" to context.getSystemService(PowerManager::class.java)
                .isIgnoringBatteryOptimizations(context.packageName),
            "pendingCount" to state.array("pending").length(),
            "pendingEntries" to codecValue(state.array("pending")),
            "scheduledAlarmCount" to (state.optJSONObject("osSchedules")?.length() ?: 0),
            "activeEntry" to codecValue(state.array("active").optJSONObject(0)),
            "activeEntries" to codecValue(state.array("active")),
            "schedulingErrors" to codecValue(state.array("schedulingErrors")),
            "nativeExtendedCount" to state.array("pending").objects().count { it.optBoolean("nativeExtended") },
            "supportsExactShuffleFrequencies" to false,
            "supportsSelectionProgram" to true,
            "supportedProgramFrequencies" to NativeSelectionProgram.frequencies,
            "selectionPrograms" to codecValue(JSONObject().also { summaries ->
                val programs = state.optJSONObject("programs") ?: JSONObject()
                for (alarmId in programs.keys()) summaries.put(alarmId,
                    NativeSelectionProgram.status(programs.getJSONObject(alarmId)))
            }),
            "shuffleSelection" to "schedule_time",
            "nativeExtensionMode" to "selection_program_then_hold_local_choice",
            "snoozeCandidateMode" to "selection_program_or_legacy_cycle",
            "forceStopSupported" to false,
            "planStorage" to "device_protected",
            "planStoragePath" to planStore.devicePlanPath,
            "directBootSupported" to true,
            "requiresFirstUnlockAfterBoot" to false,
            "customSoundsRequireFirstUnlock" to true
        )
    }
}
