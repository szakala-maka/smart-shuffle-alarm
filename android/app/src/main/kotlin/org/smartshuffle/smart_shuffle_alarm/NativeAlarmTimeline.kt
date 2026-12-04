package org.smartshuffle.smart_shuffle_alarm

import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZonedDateTime

/** Wall-clock timing only: never draws a selection or changes activation counters. */
internal object NativeAlarmTimeline {
    const val HORIZON = 14
    private const val LATE_TOLERANCE_MS = 60_000L
    const val TIME_SET = "android.intent.action.TIME_SET"
    const val TIMEZONE_CHANGED = "android.intent.action.TIMEZONE_CHANGED"

    fun zone(recurrence: JSONObject, systemZone: ZoneId = ZoneId.systemDefault()): ZoneId {
        val name = recurrence.optString("timeZone", "local")
        return if (name.isBlank() || name == "local" || name == "system") systemZone else ZoneId.of(name)
    }

    /** Dart resolves entries to IANA zones; definitions retain the user's timezone policy. */
    fun applyDefinition(entry: JSONObject, definition: JSONObject) {
        definition.optJSONObject("recurrence")?.let { entry.put("recurrence", it.copyJson()) }
    }

    fun applyProgramPolicy(program: JSONObject, definition: JSONObject) {
        definition.optJSONObject("recurrence")?.let {
            program.put("timeZone", it.optString("timeZone", "local"))
        }
    }

    fun resolveLocal(date: LocalDate, recurrence: JSONObject, systemZone: ZoneId = ZoneId.systemDefault()): Long {
        val zone = zone(recurrence, systemZone)
        val local = date.atTime(LocalTime.of(recurrence.getInt("hour"), recurrence.getInt("minute")))
        val offsets = zone.rules.getValidOffsets(local)
        val resolved = if (offsets.isEmpty()) zone.rules.getTransition(local).dateTimeAfter.atZone(zone)
            else ZonedDateTime.ofLocal(local, zone, offsets.first())
        return resolved.toInstant().toEpochMilli()
    }

    private fun nextAfter(template: JSONObject, afterMs: Long, systemZone: ZoneId): Long? {
        val recurrence = template.optJSONObject("recurrence") ?: return null
        val oneShot = recurrence.optString("oneShotDate").takeIf { it.isNotBlank() && it != "null" }
        if (oneShot != null) return resolveLocal(LocalDate.parse(oneShot.take(10)), recurrence, systemZone)
            .takeIf { it > afterMs }
        val weekdays = (0 until recurrence.array("weekdays").length())
            .map { recurrence.array("weekdays").getInt(it) }.toSet()
        if (weekdays.isEmpty()) return null
        val date = Instant.ofEpochMilli(afterMs).atZone(zone(recurrence, systemZone)).toLocalDate()
        for (day in 0L..8L) {
            val candidateDate = date.plusDays(day)
            if (candidateDate.dayOfWeek.value !in weekdays) continue
            val candidate = resolveLocal(candidateDate, recurrence, systemZone)
            if (candidate > afterMs) return candidate
        }
        return null
    }

    private fun day(entry: JSONObject, systemZone: ZoneId): String? =
        entry.optString("localDate").takeIf { it.isNotBlank() }
            ?: entry.optJSONObject("recurrence")?.let {
                Instant.ofEpochMilli(entry.getLong("fireAtMs")).atZone(zone(it, systemZone)).toLocalDate().toString()
            }

    private fun slot(entry: JSONObject, systemZone: ZoneId): String? {
        val date = day(entry, systemZone) ?: return null
        val recurrence = entry.optJSONObject("recurrence") ?: return null
        return "${entry.getString("alarmId")}:$date:${recurrence.getInt("hour")}:${recurrence.getInt("minute")}"
    }

    fun consume(state: JSONObject, entry: JSONObject, systemZone: ZoneId = ZoneId.systemDefault()) {
        state.put("consumed", jsonArray((state.array("consumed").strings() + entry.getString("id")).distinct().takeLast(2048)))
        if (!entry.optBoolean("isSnooze")) slot(entry, systemZone)?.let { token ->
            state.put("consumedRegularDays", jsonArray((state.array("consumedRegularDays").strings() + token)
                .distinct().takeLast(2048)))
        }
    }

    /** Upgrade old ID-only protection before replacing the old resolved-zone entries. */
    fun migrateConsumedDays(state: JSONObject, systemZone: ZoneId = ZoneId.systemDefault()) {
        if (state.optBoolean("consumedRegularDaysMigrated")) return
        val days = state.array("consumedRegularDays").strings().toMutableSet()
        for (definition in state.array("alarms").objects()) {
            val alarmId = definition.getString("id")
            val recurrence = state.array("pending").objects().firstOrNull {
                it.getString("alarmId") == alarmId && !it.optBoolean("isSnooze")
            }?.optJSONObject("recurrence") ?: definition.optJSONObject("template")?.optJSONObject("recurrence")
                ?: definition.optJSONObject("recurrence") ?: continue
            for (key in state.array("consumed").strings()) {
                val epoch = when {
                    key.startsWith("native:$alarmId:") -> key.removePrefix("native:$alarmId:").toLongOrNull()
                    key.startsWith("$alarmId:") -> key.removePrefix("$alarmId:").toLongOrNull()
                    else -> null
                } ?: continue
                val local = Instant.ofEpochMilli(epoch).atZone(zone(recurrence, systemZone))
                val date = local.toLocalDate()
                // Preserve the configured slot through DST gaps, but do not
                // assign an edited alarm's new hour to an older consumed ID.
                val matches = resolveLocal(date, recurrence, systemZone) == epoch
                val hour = if (matches) recurrence.getInt("hour") else local.hour
                val minute = if (matches) recurrence.getInt("minute") else local.minute
                days.add("$alarmId:$date:$hour:$minute")
            }
        }
        state.put("consumedRegularDays", jsonArray(days.toList().takeLast(2048)))
            .put("consumedRegularDaysMigrated", true)
    }

    fun isProtected(state: JSONObject, entry: JSONObject, systemZone: ZoneId = ZoneId.systemDefault()): Boolean {
        val alarmId = entry.getString("alarmId")
        val fireAt = entry.getLong("fireAtMs")
        val consumed = state.array("consumed").strings().toSet()
        if (entry.getString("id") in consumed) return true
        if (entry.optBoolean("isSnooze")) return state.array("active").objects().any {
            it.getString("id") == entry.getString("id")
        }
        if ("$alarmId:$fireAt" in consumed || "native:$alarmId:$fireAt" in consumed) return true
        val occurrenceSlot = slot(entry, systemZone)
        if (occurrenceSlot != null && occurrenceSlot in state.array("consumedRegularDays").strings()) return true
        return state.array("active").objects().any {
            it.getString("id") == entry.getString("id") ||
                it.getString("alarmId") == alarmId && !it.optBoolean("isSnooze") && occurrenceSlot != null && slot(it, systemZone) == occurrenceSlot
        }
    }

    fun clearSelectionSnapshot(entry: JSONObject) {
        for (name in listOf("programId", "programIndex", "programCursor", "activation", "selectedSoundId",
            "actualSoundId", "shuffleState", "programExhausted", "selectionDayKey", "programSounds")) entry.remove(name)
    }

    fun maintain(state: JSONObject, reason: String, nowMs: Long, systemZone: ZoneId,
                 missed: (JSONObject) -> Unit) {
        migrateConsumedDays(state, systemZone)
        val active = state.array("active").objects().toMutableList()
        val pending = state.array("pending").objects().toMutableList()
        val definitions = state.array("alarms").objects().associateBy { it.getString("id") }
        val rebuild = reason == TIME_SET || reason == TIMEZONE_CHANGED
        for (definition in definitions.values) {
            definition.optJSONObject("template")?.let { applyDefinition(it, definition) }
            state.optJSONObject("programs")?.optJSONObject(definition.getString("id"))
                ?.optJSONObject("program")?.let { applyProgramPolicy(it, definition) }
        }
        for (entry in pending.filter { !it.optBoolean("isSnooze") }) {
            definitions[entry.getString("alarmId")]?.let { applyDefinition(entry, it) }
            if (reason == TIMEZONE_CHANGED) {
                val recurrence = entry.optJSONObject("recurrence") ?: continue
                val date = day(entry, systemZone) ?: continue
                entry.put("fireAtMs", resolveLocal(LocalDate.parse(date), recurrence, systemZone))
            }
        }
        for (entry in pending.filter { it.getLong("fireAtMs") <= nowMs }) {
            pending.remove(entry)
            if (isProtected(state, entry, systemZone)) continue
            consume(state, entry, systemZone)
            if (nowMs - entry.getLong("fireAtMs") <= LATE_TOLERANCE_MS) {
                if (active.none { it.getString("id") == entry.getString("id") }) active.add(entry)
            } else missed(entry)
        }
        state.put("active", jsonArray(active))
        val previousRegular = pending.filter { !it.optBoolean("isSnooze") }
        if (rebuild) pending.removeAll { !it.optBoolean("isSnooze") }
        for (definition in definitions.values.filter { it.optBoolean("enabled", true) }) {
            val alarmId = definition.getString("id")
            val regular = pending.filter { it.getString("alarmId") == alarmId && !it.optBoolean("isSnooze") }
                .sortedBy { it.getLong("fireAtMs") }.toMutableList()
            val template = (regular.lastOrNull() ?: definition.getJSONObject("template")).copyJson()
            applyDefinition(template, definition)
            // Start at the new now after clock changes, even before the old horizon.
            var after = maxOf(nowMs, regular.lastOrNull()?.getLong("fireAtMs") ?: nowMs)
            while (regular.size < HORIZON) {
                val fireAt = nextAfter(template, after, systemZone) ?: break
                val entry = (if (rebuild) previousRegular.firstOrNull {
                    it.getString("alarmId") == alarmId && it.getLong("fireAtMs") == fireAt
                } else null)?.copyJson() ?: template.copyJson().put("id", "native:$alarmId:$fireAt")
                    .put("fireAtMs", fireAt).put("nativeExtended", true)
                    .put("isSnooze", false).put("snoozeCursor", 0).also {
                        for (name in listOf("originId", "ringLogged", "playedUri", "selectionApplied", "fallbackLoggedUri")) it.remove(name)
                        clearSelectionSnapshot(it)
                    }
                entry.put("localDate", Instant.ofEpochMilli(fireAt)
                    .atZone(zone(entry.getJSONObject("recurrence"), systemZone)).toLocalDate().toString())
                if (!isProtected(state, entry, systemZone)) {
                    regular.add(entry)
                    pending.add(entry)
                }
                after = fireAt
            }
        }
        state.put("pending", jsonArray(pending.sortedBy { it.getLong("fireAtMs") }))
    }
}
