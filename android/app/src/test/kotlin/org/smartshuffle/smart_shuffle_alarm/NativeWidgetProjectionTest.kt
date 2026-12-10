package org.smartshuffle.smart_shuffle_alarm

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class NativeWidgetProjectionTest {
    private val now = 1_800_000_000_000L
    private fun entry(alarmId: String = "alarm", at: Long = now + 60_000, snooze: Boolean = false) =
        JSONObject().put("id", "$alarmId:$at").put("alarmId", alarmId)
            .put("fireAtMs", at).put("label", "Old label").put("isSnooze", snooze)

    private fun state(vararg entries: JSONObject): JSONObject = JSONObject()
        .put("alarms", JSONArray(entries.map { it.optString("alarmId") }.distinct().map {
            JSONObject().put("id", it).put("enabled", true).put("label", "Wake up")
        }))
        .put("pending", JSONArray(entries.toList())).put("active", JSONArray())
        .put("osScheduleBootCount", 7)
        .put("osSchedules", JSONObject().also { schedules ->
            for ((id, choices) in entries.groupBy { it.optString("alarmId") }) {
                val next = choices.minBy { it.getLong("fireAtMs") }
                schedules.put(id, "${next.getString("id")}:${next.getLong("fireAtMs")}")
            }
        })

    private fun project(state: JSONObject, exact: Boolean = true, boot: Int = 7) =
        NativeWidgetProjection.project(state, now, exact, boot)

    @Test fun earliestConfirmedRegistrationUsesCurrentDefinitionLabelWithoutMutatingState() {
        val later = entry("later", now + 120_000)
        val earlier = entry("earlier")
        val state = state(later, earlier)
        val before = state.toString()
        val result = project(state)
        assertEquals(NativeWidgetProjection.Kind.NEXT, result.kind)
        assertEquals("earlier", result.alarmId)
        assertEquals(now + 60_000, result.fireAtMs)
        assertEquals("Wake up", result.label)
        assertEquals(before, state.toString())
        state.getJSONArray("alarms").objects().first { it.getString("id") == "earlier" }.put("label", "")
        assertEquals("", project(state).label)
    }

    @Test fun disabledConsumedOneShotStillShowsRegisteredSnooze() {
        val state = state(entry(snooze = true))
        state.getJSONArray("alarms").getJSONObject(0).put("enabled", false)
        assertEquals(NativeWidgetProjection.Kind.SNOOZED, project(state).kind)
    }

    @Test fun activeDisabledOneShotTakesPriorityOverFutureAlarmAndDeniedGrant() {
        val active = entry("active", now - 60_000)
        val state = state(active, entry("next"))
        state.getJSONArray("alarms").getJSONObject(0).put("enabled", false)
        state.put("active", JSONArray(listOf(active)))
        val result = project(state, exact = false)
        assertEquals(NativeWidgetProjection.Kind.RINGING, result.kind)
        assertEquals("active", result.alarmId)
    }

    @Test fun disabledRegularAndDeletedDefinitionsNeverAppear() {
        val state = state(entry("disabled"), entry("deleted", snooze = true))
        state.put("alarms", JSONArray(listOf(JSONObject().put("id", "disabled").put("enabled", false))))
        state.put("active", JSONArray(listOf(entry("deleted"))))
        assertEquals(NativeWidgetProjection.Kind.NONE, project(state).kind)
    }

    @Test fun revokedPermissionCannotShowStaleRegistrationAsScheduled() {
        assertEquals(NativeWidgetProjection.Kind.NOT_SCHEDULED, project(state(entry()), exact = false).kind)
    }

    @Test fun runtimeFailureOverridesAnOtherwiseMatchingRegistration() {
        val state = state(entry()).put("schedulingErrors", JSONArray(listOf(
            JSONObject().put("alarmId", "alarm").put("error", "IllegalStateException")
        )))
        assertEquals(NativeWidgetProjection.Kind.NOT_SCHEDULED, project(state).kind)
    }

    @Test fun failureForAnotherAlarmDoesNotHideValidNextAlarm() {
        val state = state(entry()).put("schedulingErrors", JSONArray(listOf(
            JSONObject().put("alarmId", "other").put("error", "exact_alarm_permission_denied")
        )))
        assertEquals(NativeWidgetProjection.Kind.NEXT, project(state).kind)
    }

    @Test fun editedOccurrenceNeedsItsOwnMatchingRegistration() {
        val state = state(entry())
        state.getJSONArray("pending").getJSONObject(0).put("fireAtMs", now + 180_000)
        assertEquals(NativeWidgetProjection.Kind.NOT_SCHEDULED, project(state).kind)
        state.put("osSchedules", JSONObject())
        assertEquals(NativeWidgetProjection.Kind.NOT_SCHEDULED, project(state).kind)
    }

    @Test fun registrationsFromPreviousBootOrUnknownBootCannotBeClaimed() {
        val state = state(entry())
        assertEquals(NativeWidgetProjection.Kind.NOT_SCHEDULED, project(state, boot = 8).kind)
        assertEquals(NativeWidgetProjection.Kind.NOT_SCHEDULED, project(state, boot = -1).kind)
        state.remove("osScheduleBootCount")
        assertEquals(NativeWidgetProjection.Kind.NOT_SCHEDULED, project(state).kind)
    }

    @Test fun expiredAndMalformedEntriesDoNotBecomeUpcomingAlarms() {
        val state = state(entry(at = now - 1), entry("future", now + 120_000))
        state.getJSONArray("pending").put(JSONObject().put("alarmId", "future"))
        assertEquals("future", project(state).alarmId)
        assertEquals(NativeWidgetProjection.Kind.NONE, project(JSONObject()).kind)
    }

    @Test fun earlierUnregisteredAlarmRemainsVisibleAsProblemInsteadOfSkippingToLaterArmedAlarm() {
        val state = state(entry("problem"), entry("armed", now + 120_000))
        state.getJSONObject("osSchedules").remove("problem")
        val result = project(state)
        assertEquals("problem", result.alarmId)
        assertEquals(NativeWidgetProjection.Kind.NOT_SCHEDULED, result.kind)
    }
}
