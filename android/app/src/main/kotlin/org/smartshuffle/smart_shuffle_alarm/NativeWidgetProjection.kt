package org.smartshuffle.smart_shuffle_alarm

import org.json.JSONObject

/** Read-only projection. A pending plan alone is not proof of an OS registration. */
internal object NativeWidgetProjection {
    enum class Kind { NONE, NEXT, SNOOZED, RINGING, NOT_SCHEDULED }

    data class Model(
        val kind: Kind,
        val alarmId: String? = null,
        val label: String = "",
        val fireAtMs: Long? = null
    )

    fun project(state: JSONObject, nowMs: Long, exactAllowed: Boolean, bootCount: Int): Model {
        val definitions = state.array("alarms").objects().associateBy { it.optString("id") }
        fun label(entry: JSONObject): String {
            val definition = definitions[entry.optString("alarmId")]
            // An explicitly cleared label must not revive the occurrence's stale label.
            val source = if (definition != null && definition.has("label")) definition else entry
            return source.optString("label").takeUnless { it == "null" }.orEmpty()
        }

        // Consumed one-shots are disabled while their active ring / snooze still exists.
        state.array("active").objects().firstOrNull {
            it.optString("alarmId") in definitions
        }?.let {
            return Model(Kind.RINGING, it.optString("alarmId"), label(it), it.optLong("fireAtMs"))
        }

        val next = state.array("pending").objects().filter { entry ->
            val definition = definitions[entry.optString("alarmId")]
            definition != null && (definition.optBoolean("enabled", true) || entry.optBoolean("isSnooze")) &&
                entry.optLong("fireAtMs") > nowMs && entry.optString("id").isNotBlank()
        }.minWithOrNull(compareBy<JSONObject> { it.optLong("fireAtMs") }.thenBy { it.optString("id") })
            ?: return Model(Kind.NONE)
        val alarmId = next.optString("alarmId")
        val signature = "${next.optString("id")}:${next.optLong("fireAtMs")}"
        val failed = state.array("schedulingErrors").objects().any { it.optString("alarmId") == alarmId }
        val registered = exactAllowed && !failed && bootCount >= 0 &&
            state.optInt("osScheduleBootCount", -1) == bootCount &&
            state.optJSONObject("osSchedules")?.optString(alarmId) == signature
        return Model(
            when {
                !registered -> Kind.NOT_SCHEDULED
                next.optBoolean("isSnooze") -> Kind.SNOOZED
                else -> Kind.NEXT
            }, alarmId, label(next), next.optLong("fireAtMs")
        )
    }
}
