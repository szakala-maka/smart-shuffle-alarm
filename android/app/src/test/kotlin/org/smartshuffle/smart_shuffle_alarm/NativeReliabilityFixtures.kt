package org.smartshuffle.smart_shuffle_alarm

import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.ZoneId

internal object NativeReliabilityFixtures {
    fun program(frequency: String = "ring", zone: String = "Europe/Bucharest", daily: Boolean = false): JSONObject {
        val program = JSONObject("""{
          "version":1,"id":"dart-program","mode":"sequential","frequency":"ring","everyN":3,
          "timeZone":"Europe/Bucharest",
          "initialState":{"currentSoundId":null,"bag":[],"knownPool":["a","b"],"lastDayKey":null,"activations":0},
          "initialSoundUris":[],"choices":[],"dailyChoices":{},
          "sounds":{"file:///a.wav":"a","file:///b.wav":"b"}
        }""")
        fun choice(sound: String, index: Int) = JSONObject().put("soundId", sound).put("index", index)
            .put("soundUris", JSONArray(listOf("file:///$sound.wav", "asset:///sounds/fallback.wav")))
            .put("state", program.getJSONObject("initialState").copyJson().put("currentSoundId", sound))
        return program.put("frequency", frequency).put("timeZone", zone)
            .put("mode", if (daily) "daily" else "sequential")
            .put("choices", JSONArray(listOf(choice("a", 0), choice("b", 1))))
            .put("dailyChoices", JSONObject().put("2026-12-4", choice("a", 0)).put("2026-12-5", choice("b", 1)))
    }

    fun recurrence(zone: String, hour: Int = 9): JSONObject = JSONObject()
        .put("hour", hour).put("minute", 0).put("timeZone", zone)
        .put("weekdays", JSONArray(listOf(1, 2, 3, 4, 5, 6, 7))).put("oneShotDate", JSONObject.NULL)

    fun entry(date: String, zone: String = "Europe/Bucharest", hour: Int = 9): JSONObject {
        val recurrence = recurrence(zone, hour)
        val fireAt = NativeAlarmTimeline.resolveLocal(LocalDate.parse(date), recurrence, ZoneId.of(zone))
        // AlarmPlanner IDs and resolved recurrence, rather than a native-only sentinel fixture.
        return JSONObject().put("id", "alarm:$fireAt").put("alarmId", "alarm").put("fireAtMs", fireAt)
            .put("recurrence", recurrence).put("localDate", date).put("label", "Wake up")
            .put("soundUris", JSONArray(listOf("file:///a.wav", "asset:///sounds/fallback.wav")))
            .put("snoozeSoundUris", JSONArray()).put("snoozeMinutes", 5).put("vibration", true)
    }

    fun state(policy: String = "local", hour: Int = 9, firstDate: String = "2026-12-05"): JSONObject {
        val entries = (0L until 14L).map { entry(LocalDate.parse(firstDate).plusDays(it).toString(), hour = hour) }
        val definition = entries.first().copyJson().put("id", "alarm").put("enabled", true)
            .put("recurrence", recurrence(policy, hour)).put("selectionProgram", program())
            .put("template", entries.first().copyJson())
        return JSONObject().put("pending", jsonArray(entries)).put("active", JSONArray())
            .put("alarms", JSONArray(listOf(definition))).put("consumed", JSONArray()).put("events", JSONArray())
            .put("programs", JSONObject().put("alarm", NativeSelectionProgram.initialize(program())))
    }
}
