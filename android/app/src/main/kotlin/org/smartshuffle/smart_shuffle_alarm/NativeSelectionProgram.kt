package org.smartshuffle.smart_shuffle_alarm

import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId

/** Consumes Dart-selected choices only. No RNG, Flutter, file or Android APIs. */
internal object NativeSelectionProgram {
    val frequencies = listOf("ring", "day", "snooze", "dismiss", "activations", "manual")

    fun validate(program: JSONObject) {
        require(program.getInt("version") == 1) { "Unsupported selection program" }
        require(program.getString("id").isNotBlank())
        require(program.getString("frequency") in frequencies)
        require(program.getInt("everyN") > 0)
        require(program.get("timeZone") is String)
        NativeAlarmTimeline.zone(program)
        require(program.getJSONObject("initialState").getLong("activations") >= 0)
        require(program.array("choices").length() in 1..10000)
        require(program.optJSONObject("dailyChoices") != null)
        fun validateChoice(choice: JSONObject) {
            require(choice.getString("soundId").isNotBlank())
            require(choice.array("soundUris").length() > 0)
            require((0 until choice.array("soundUris").length()).all {
                choice.array("soundUris").get(it) is String
            })
            choice.getJSONObject("state")
        }
        for (i in 0 until program.array("choices").length()) {
            validateChoice(program.array("choices").getJSONObject(i))
        }
        val daily = program.getJSONObject("dailyChoices")
        for (day in daily.keys()) validateChoice(daily.getJSONObject(day))
    }

    fun initialize(program: JSONObject): JSONObject = JSONObject()
        .put("program", program.copyJson()).put("cursor", 0).put("programIndex", -1)
        .put("state", program.getJSONObject("initialState").copyJson())
        .put("soundUris", JSONArray(program.array("initialSoundUris").toString()))
        .put("programExhausted", false)

    fun reconcile(previous: JSONObject?, program: JSONObject): JSONObject {
        validate(program)
        val old = previous?.optJSONObject("program")
        return if (old?.optString("id") == program.getString("id") && codecValue(old) == codecValue(program))
            previous!! else initialize(program)
    }

    /** A snooze *action* does not activate. Call snooze only when playback starts. */
    fun advance(runtime: JSONObject, trigger: String, atMs: Long,
                systemZone: ZoneId = ZoneId.systemDefault()): JSONObject {
        val program = runtime.getJSONObject("program")
        val old = runtime.getJSONObject("state")
        val activation = trigger == "ring" || trigger == "snooze"
        val before = old.optLong("activations", 0)
        val date = Instant.ofEpochMilli(atMs).atZone(NativeAlarmTimeline.zone(program, systemZone)).toLocalDate()
        // Match ShuffleEngine's unpadded key, including at a midnight snooze.
        val day = "${date.year}-${date.monthValue}-${date.dayOfMonth}"
        val change = old.isNull("currentSoundId") || runtime.array("soundUris").length() == 0 ||
            trigger == "manual" || when (program.getString("frequency")) {
                "ring" -> activation
                "day" -> old.optString("lastDayKey") != day
                "snooze" -> trigger == "snooze"
                "dismiss" -> trigger == "dismiss"
                "activations" -> activation && before % program.getLong("everyN") == 0L
                else -> false
            }
        var selectedState = old.copyJson()
        if (change) {
            val cursor = runtime.getInt("cursor")
            val daily = program.optString("mode") == "daily"
            val choice = if (daily) program.getJSONObject("dailyChoices").optJSONObject(day)
                else program.array("choices").optJSONObject(cursor)
            if (choice != null) {
                selectedState = choice.getJSONObject("state").copyJson()
                    .put("currentSoundId", choice.getString("soundId"))
                runtime.put("soundUris", JSONArray(choice.array("soundUris").toString()))
                    .put("programIndex", if (daily) choice.optInt("index", cursor) else cursor)
                    .put("selectionDayKey", day)
            } else {
                runtime.put("programExhausted", true)
                // Never wrap a finite bag or invent random audio. Keep a safe
                // local chain, even after clock jumps outside the daily map.
                if (runtime.array("soundUris").length() == 0) {
                    val last = program.array("choices").getJSONObject(program.array("choices").length() - 1)
                    runtime.put("soundUris", JSONArray(last.array("soundUris").toString()))
                    selectedState = last.getJSONObject("state").copyJson()
                        .put("currentSoundId", last.getString("soundId"))
                }
            }
            runtime.put("cursor", cursor + 1)
        }
        selectedState.put("activations", before + if (activation) 1 else 0).put("lastDayKey", day)
        runtime.put("state", selectedState)
        return snapshot(runtime)
    }

    fun snapshot(runtime: JSONObject): JSONObject = JSONObject()
        .put("programId", runtime.getJSONObject("program").getString("id"))
        .put("programIndex", runtime.getInt("programIndex"))
        .put("programCursor", runtime.getInt("cursor"))
        .put("activation", runtime.getJSONObject("state").getLong("activations"))
        .put("selectedSoundId", runtime.getJSONObject("state").opt("currentSoundId"))
        .put("shuffleState", runtime.getJSONObject("state").copyJson())
        .put("programExhausted", runtime.optBoolean("programExhausted"))
        .put("selectionDayKey", runtime.opt("selectionDayKey"))

    fun attach(entry: JSONObject, runtime: JSONObject) {
        val snapshot = snapshot(runtime)
        for (name in snapshot.keys()) entry.put(name, snapshot.get(name))
        entry.put("soundUris", JSONArray(runtime.array("soundUris").toString()))
        // An active ring can outlive replacement of its program on app resume.
        entry.put("programSounds", runtime.getJSONObject("program").optJSONObject("sounds")?.copyJson() ?: JSONObject())
    }

    fun recordPlayback(entry: JSONObject, runtime: JSONObject?, uri: String) {
        if (!entry.has("programId")) return
        val soundId = entry.optJSONObject("programSounds")?.optString(uri)?.takeIf { it.isNotBlank() }
            ?: "native-fallback"
        entry.optJSONObject("shuffleState")?.put("currentSoundId", soundId)
        entry.put("actualSoundId", soundId)
        // A later manual action or replacement may already hold a new choice.
        if (runtime != null && runtime.getJSONObject("program").getString("id") == entry.optString("programId") &&
            runtime.getInt("cursor") == entry.optInt("programCursor") &&
            runtime.getJSONObject("state").getLong("activations") == entry.optLong("activation")) {
            runtime.getJSONObject("state").put("currentSoundId", soundId)
        }
    }

    /** A late decoder callback may describe an older activation than the retained choice. */
    fun attachRetainedState(event: JSONObject, runtime: JSONObject?) {
        runtime?.optJSONObject("state")?.let { event.put("retainedShuffleState", it.copyJson()) }
    }

    fun status(runtime: JSONObject): JSONObject {
        val program = runtime.getJSONObject("program")
        return snapshot(runtime).put("frequency", program.getString("frequency"))
            .put("choiceCount", program.array("choices").length())
            .put("remainingChoices", if (program.optString("mode") == "daily") JSONObject.NULL
                else maxOf(0, program.array("choices").length() - runtime.getInt("cursor")))
            .put("dailyDayCount", program.getJSONObject("dailyChoices").length())
            .put("firstDayKey", program.opt("firstDayKey"))
            .put("lastDayKey", program.opt("lastDayKey"))
    }
}
