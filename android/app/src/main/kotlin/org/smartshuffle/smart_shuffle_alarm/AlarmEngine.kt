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
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZonedDateTime
import java.util.UUID

/** All state transitions are serialized in this process and committed before OS side effects. */
internal object AlarmEngine {
    const val CHANNEL = "org.smartshuffle/alarm"
    const val ACTION_FIRE = "org.smartshuffle.alarm.FIRE"
    const val ACTION_SNOOZE = "org.smartshuffle.alarm.SNOOZE"
    const val ACTION_DISMISS = "org.smartshuffle.alarm.DISMISS"
    const val ACTION_REFRESH = "org.smartshuffle.alarm.REFRESH"
    const val NOTIFICATION_CHANNEL = "ringing_alarms_v1"
    private const val HORIZON = 14
    private const val LATE_TOLERANCE_MS = 60_000L

    private fun store(context: Context) = NativePlanStore(context.applicationContext)
    private fun manager(context: Context) = context.getSystemService(AlarmManager::class.java)
    private fun now() = System.currentTimeMillis()
    private fun id(entry: JSONObject) = entry.getString("alarmId")
    private fun key(entry: JSONObject) = entry.getString("id")

    @Synchronized
    fun schedule(context: Context, arguments: Map<*, *>): Map<String, Any?> {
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
            // Definitions may override recurrence/settings; entry values are already resolved.
            for (field in listOf("recurrence", "label", "soundUris", "snoozeMinutes", "vibration", "snoozeSoundUris", "selectionProgram")) {
                if (definition.has(field)) template.put(field, definition.get(field))
            }
            definition.put("id", alarmId).put("template", normalizeEntry(template))
        }
        require(alarms.map { it.getString("id") }.distinct().size == alarms.size) { "Duplicate alarm id" }
        val defined = alarms.map { it.getString("id") }.toSet()
        val enabled = alarms.filter { it.optBoolean("enabled", true) }.map { it.getString("id") }.toSet()
        require(supplied.all { id(it) in enabled }) { "Every entry requires an enabled alarm definition" }
        val state = store(context).read()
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
                programs.put(alarmId, NativeSelectionProgram.reconcile(previous, incoming))
            } else if (previous != null && !definition.optBoolean("enabled", true)) {
                // Disabled consumed one-shots may still have native snoozes.
                programs.put(alarmId, previous)
            }
            definition.remove("selectionProgram")
            template.remove("selectionProgram")
        }
        for (entry in supplied) entry.remove("selectionProgram")
        state.put("programs", programs)
        val consumed = state.array("consumed").strings().toSet()
        val activeIds = state.array("active").objects().map(::key).toSet()
        // A Dart refresh must not overwrite an in-flight native snooze or restart an active occurrence.
        val snoozes = state.array("pending").objects()
            .filter { it.optBoolean("isSnooze") && id(it) in defined }
        val regular = supplied.filter {
            key(it) !in consumed && key(it) !in activeIds && !it.optBoolean("isSnooze")
        }.groupBy(::id).values.flatMap { entries -> entries.sortedBy { it.getLong("fireAtMs") }.take(HORIZON) }
        state.put("pending", jsonArray(regular + snoozes)).put("alarms", jsonArray(alarms))
        maintain(state, "schedule")
        store(context).write(state)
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

    private fun zone(recurrence: JSONObject): ZoneId {
        val name = recurrence.optString("timeZone", "local")
        return if (name.isBlank() || name == "local" || name == "system") ZoneId.systemDefault()
        else ZoneId.of(name)
    }

    private fun nextAfter(template: JSONObject, afterMs: Long): Long? {
        val recurrence = template.optJSONObject("recurrence") ?: return null
        val oneShot = recurrence.optString("oneShotDate").takeIf { it.isNotBlank() && it != "null" }
        if (oneShot != null) {
            val candidate = resolveLocal(LocalDate.parse(oneShot.take(10)), recurrence)
            return candidate.takeIf { it > afterMs }
        }
        val weekdays = (0 until recurrence.array("weekdays").length())
            .map { recurrence.array("weekdays").getInt(it) }.toSet()
        if (weekdays.isEmpty()) return null // one-shot, never silently make it daily
        val zone = zone(recurrence)
        val date = Instant.ofEpochMilli(afterMs).atZone(zone).toLocalDate()
        for (day in 0L..8L) {
            val candidateDate = date.plusDays(day)
            if (candidateDate.dayOfWeek.value !in weekdays) continue
            val candidate = resolveLocal(candidateDate, recurrence)
            if (candidate > afterMs) return candidate
        }
        return null
    }

    /** Match Dart: first valid local minute after a DST gap, earlier instant for an overlap. */
    private fun resolveLocal(date: LocalDate, recurrence: JSONObject): Long {
        val zone = zone(recurrence)
        val local = date.atTime(LocalTime.of(recurrence.getInt("hour"), recurrence.getInt("minute")))
        val offsets = zone.rules.getValidOffsets(local)
        val resolved = if (offsets.isEmpty()) zone.rules.getTransition(local).dateTimeAfter.atZone(zone)
        else ZonedDateTime.ofLocal(local, zone, offsets.first())
        return resolved.toInstant().toEpochMilli()
    }

    private fun addEvent(state: JSONObject, entry: JSONObject, type: String, uri: String? = null) {
        val event = JSONObject().put("id", UUID.randomUUID().toString())
            .put("alarmId", id(entry)).put("occurrenceId", entry.optString("originId", key(entry)))
            .put("type", type).put("atMs", now())
            .put("isSnooze", entry.optBoolean("isSnooze", false))
            .put("snoozeCursor", entry.optInt("snoozeCursor", 0))
        if (uri != null) event.put("soundUri", uri)
        for (name in listOf("programId", "programIndex", "programCursor", "activation",
            "selectedSoundId", "actualSoundId", "shuffleState", "programExhausted", "selectionDayKey")) {
            if (entry.has(name)) event.put(name, entry.get(name))
        }
        state.array("events").put(event).also { state.put("events", it) }
    }

    private fun consume(state: JSONObject, entry: JSONObject) {
        val consumed = state.array("consumed").strings().toMutableList()
        if (key(entry) !in consumed) consumed.add(key(entry))
        state.put("consumed", jsonArray(consumed.takeLast(2048)))
    }

    private fun maintain(state: JSONObject, reason: String) {
        val time = now()
        val active = state.array("active").objects().toMutableList()
        val pending = state.array("pending").objects().toMutableList()
        if (reason == Intent.ACTION_TIMEZONE_CHANGED) {
            for (entry in pending.filter { !it.optBoolean("isSnooze") }) {
                val recurrence = entry.optJSONObject("recurrence") ?: continue
                val date = entry.optString("localDate").takeIf { it.isNotBlank() } ?: continue
                entry.put("fireAtMs", resolveLocal(LocalDate.parse(date), recurrence))
            }
        }
        for (entry in pending.filter { it.getLong("fireAtMs") <= time }) {
            pending.remove(entry)
            consume(state, entry)
            if (time - entry.getLong("fireAtMs") <= LATE_TOLERANCE_MS) {
                if (active.none { key(it) == key(entry) }) active.add(entry)
            } else addEvent(state, entry, "missed")
        }
        for (definition in state.array("alarms").objects().filter { it.optBoolean("enabled", true) }) {
            val alarmId = definition.getString("id")
            val regular = pending.filter { id(it) == alarmId && !it.optBoolean("isSnooze") }
                .sortedBy { it.getLong("fireAtMs") }.toMutableList()
            // Timing extends independently from the action-indexed selection program.
            val template = regular.lastOrNull() ?: definition.getJSONObject("template")
            var after = maxOf(time, regular.lastOrNull()?.getLong("fireAtMs") ?: time,
                active.filter { id(it) == alarmId }.maxOfOrNull { it.getLong("fireAtMs") } ?: time)
            while (regular.size < HORIZON) {
                val fireAt = nextAfter(template, after) ?: break
                val entry = template.copyJson().put("id", "native:$alarmId:$fireAt")
                    .put("fireAtMs", fireAt).put("nativeExtended", true)
                    .put("isSnooze", false).put("snoozeCursor", 0)
                entry.remove("originId")
                entry.remove("ringLogged")
                entry.remove("playedUri")
                entry.remove("selectionApplied")
                clearSelectionSnapshot(entry)
                entry.put("localDate", Instant.ofEpochMilli(fireAt)
                    .atZone(zone(entry.getJSONObject("recurrence"))).toLocalDate().toString())
                if (key(entry) !in state.array("consumed").strings() && active.none { key(it) == key(entry) }) {
                    regular.add(entry)
                    pending.add(entry)
                }
                after = fireAt
            }
        }
        state.put("pending", jsonArray(pending.sortedBy { it.getLong("fireAtMs") }))
            .put("active", jsonArray(active))
    }

    @Synchronized
    fun reconcile(context: Context, reason: String, force: Boolean = true): Boolean {
        val state = store(context).read()
        maintain(state, reason)
        store(context).write(state)
        arm(context, state, force)
        return state.array("active").length() > 0
    }

    @Synchronized
    fun fire(context: Context, alarmId: String, occurrenceId: String): Boolean {
        val state = store(context).read()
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
        store(context).write(state)
        arm(context, state, force = false)
        return true
    }

    @Synchronized
    fun action(context: Context, alarmId: String, snooze: Boolean): Boolean {
        val state = store(context).read()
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
            clearSelectionSnapshot(next)
            state.array("pending").put(next).also { state.put("pending", it) }
        }
        state.optJSONObject("programs")?.optJSONObject(alarmId)?.let { runtime ->
            if (!snooze) NativeSelectionProgram.advance(runtime, "dismiss", now())
            NativeSelectionProgram.attach(entry, runtime)
        }
        addEvent(state, entry, if (snooze) "snooze" else "dismiss", entry.optString("playedUri").ifBlank { null })
        state.put("active", jsonArray(active))
        maintain(state, "action")
        store(context).write(state)
        arm(context, state, force = false)
        return true
    }

    @Synchronized
    fun active(context: Context): JSONObject? = store(context).read().array("active").optJSONObject(0)

    /** Prepare only the alarm actually about to play; queued alarms must not count early. */
    @Synchronized
    fun playbackEntry(context: Context): JSONObject? {
        val state = store(context).read()
        val entry = state.array("active").optJSONObject(0) ?: return null
        if (!entry.optBoolean("selectionApplied")) {
            state.optJSONObject("programs")?.optJSONObject(id(entry))?.let { runtime ->
                NativeSelectionProgram.advance(runtime, if (entry.optBoolean("isSnooze")) "snooze" else "ring", now())
                NativeSelectionProgram.attach(entry, runtime)
            }
            entry.put("selectionApplied", true)
            store(context).write(state)
        }
        return entry
    }

    private fun clearSelectionSnapshot(entry: JSONObject) {
        for (name in listOf("programId", "programIndex", "programCursor", "activation",
            "selectedSoundId", "actualSoundId", "shuffleState", "programExhausted", "selectionDayKey", "programSounds")) entry.remove(name)
    }

    @Synchronized
    fun manual(context: Context, alarmId: String): Boolean {
        val state = store(context).read()
        val runtime = state.optJSONObject("programs")?.optJSONObject(alarmId) ?: return false
        NativeSelectionProgram.advance(runtime, "manual", now())
        val entry = JSONObject().put("id", "manual:${UUID.randomUUID()}").put("alarmId", alarmId)
        NativeSelectionProgram.attach(entry, runtime)
        addEvent(state, entry, "manual")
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
        val entry = state.array("active").objects().firstOrNull { key(it) == occurrenceId } ?: return
        entry.put("playedUri", uri)
        // Preserve the consumed bag, but expose the actual successful sound.
        val runtime = state.optJSONObject("programs")?.optJSONObject(id(entry))
        NativeSelectionProgram.recordPlayback(entry, runtime, uri)
        if (!entry.optBoolean("ringLogged")) {
            addEvent(state, entry, "ring", uri)
            entry.put("ringLogged", true)
        }
        if (fallback) addEvent(state, entry, "fallback", uri)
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
        store(context).write(state)
    }

    @Synchronized
    fun status(context: Context): Map<String, Any?> {
        val state = store(context).read()
        val notifications = context.getSystemService(NotificationManager::class.java)
        val exact = Build.VERSION.SDK_INT < 31 || manager(context).canScheduleExactAlarms()
        val notificationPermission = Build.VERSION.SDK_INT < 33 ||
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        val channel = notifications.getNotificationChannel(NOTIFICATION_CHANNEL)
        val channelEnabled = channel == null || channel.importance != NotificationManager.IMPORTANCE_NONE
        val fullScreen = Build.VERSION.SDK_INT < 34 || notifications.canUseFullScreenIntent()
        return mapOf(
            "platform" to "android", "exactAlarms" to exact,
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
            "forceStopSupported" to false, "requiresFirstUnlockAfterBoot" to true
        )
    }
}
