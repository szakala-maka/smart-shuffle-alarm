package org.smartshuffle.smart_shuffle_alarm

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

class NativeAlarmTimelineTest {
    private val bucharest = ZoneId.of("Europe/Bucharest")
    private val london = ZoneId.of("Europe/London")
    private fun ms(value: String) = Instant.parse(value).toEpochMilli()
    private fun maintain(state: JSONObject, reason: String, now: String, zone: ZoneId = bucharest): List<JSONObject> {
        val missed = mutableListOf<JSONObject>()
        NativeAlarmTimeline.maintain(state, reason, ms(now), zone) { missed.add(it.copyJson()) }
        return missed
    }
    private fun regular(state: JSONObject) = state.array("pending").objects().filter { !it.optBoolean("isSnooze") }

    @Test fun dartResolvedEntriesFollowAuthoritativeLocalDefinitionAfterTravel() {
        for (alias in listOf("local", "system")) {
            val state = NativeReliabilityFixtures.state(policy = alias)
            val runtime = state.getJSONObject("programs").getJSONObject("alarm")
            NativeSelectionProgram.advance(runtime, "ring", ms("2026-12-04T07:00:00Z"))
            val cursor = runtime.getInt("cursor")
            maintain(state, NativeAlarmTimeline.TIMEZONE_CHANGED, "2026-12-04T08:00:00Z", london)
            val first = regular(state).first()
            assertEquals(ms("2026-12-04T09:00:00Z"), first.getLong("fireAtMs"))
            assertEquals(alias, first.getJSONObject("recurrence").getString("timeZone"))
            assertEquals(alias, runtime.getJSONObject("program").getString("timeZone"))
            assertEquals(cursor, runtime.getInt("cursor"))
            assertEquals(1L, runtime.getJSONObject("state").getLong("activations"))
            assertEquals(14, regular(state).size)
            assertEquals(ms("2026-12-17T09:00:00Z"), regular(state).last().getLong("fireAtMs"))
        }
    }

    @Test fun explicitIanaDefinitionRemainsFixedWhenDeviceTravels() {
        val state = NativeReliabilityFixtures.state(policy = "Europe/Bucharest")
        maintain(state, NativeAlarmTimeline.TIMEZONE_CHANGED, "2026-12-04T08:00:00Z", london)
        assertEquals(ms("2026-12-05T07:00:00Z"), regular(state).first().getLong("fireAtMs"))
        assertEquals("Europe/Bucharest", state.getJSONObject("programs").getJSONObject("alarm")
            .getJSONObject("program").getString("timeZone"))
    }

    @Test fun backwardClockRebuildsBeforeFirstOldHorizonEntry() {
        // Created Dec 4 08:00 in Bucharest: tomorrow Dec 5 is initially first.
        val state = NativeReliabilityFixtures.state(hour = 7)
        val runtimeBefore = state.getJSONObject("programs").copyJson()
        assertEquals("2026-12-05", regular(state).first().getString("localDate"))
        val missed = maintain(state, NativeAlarmTimeline.TIME_SET, "2026-12-03T06:00:00Z")
        assertEquals("2026-12-04", regular(state).first().getString("localDate"))
        assertEquals(ms("2026-12-04T05:00:00Z"), regular(state).first().getLong("fireAtMs"))
        assertTrue(missed.isEmpty())
        val runtime = state.getJSONObject("programs").getJSONObject("alarm")
        // Only policy changes from resolved IANA to local; all selection state remains untouched.
        val expected = runtimeBefore.getJSONObject("alarm")
        expected.getJSONObject("program").put("timeZone", "local")
        assertEquals(codecValue(expected), codecValue(runtime))
    }

    @Test fun clockChangesPreserveAbsoluteSnoozesActiveAndConsumedDateProtection() {
        val state = NativeReliabilityFixtures.state(hour = 7)
        val consumed = NativeReliabilityFixtures.entry("2026-12-04", hour = 7)
        NativeAlarmTimeline.consume(state, consumed, bucharest)
        val active = NativeReliabilityFixtures.entry("2026-12-05", hour = 7).put("selectionApplied", true)
        state.put("active", JSONArray(listOf(active)))
        val snooze = consumed.copyJson().put("id", "snooze:uuid").put("isSnooze", true)
            .put("fireAtMs", ms("2026-12-03T07:05:00Z")).put("snoozeCursor", 1)
        state.array("pending").put(snooze)
        val activeBefore = codecValue(active)
        val snoozeBefore = codecValue(snooze)
        maintain(state, NativeAlarmTimeline.TIME_SET, "2026-12-03T06:00:00Z")
        assertEquals("2026-12-06", regular(state).first().getString("localDate"))
        assertEquals(activeBefore, codecValue(state.array("active").getJSONObject(0)))
        assertEquals(snoozeBefore, codecValue(state.array("pending").objects().single { it.optBoolean("isSnooze") }))
        assertFalse(NativeAlarmTimeline.isProtected(state, snooze, bucharest))
        assertTrue(NativeAlarmTimeline.isProtected(state,
            consumed.copyJson().put("id", "native:alarm:${consumed.getLong("fireAtMs")}"), bucharest))
    }

    @Test fun legacyConsumedDartIdMigratesBeforeTravelAndDoesNotRingDateAgain() {
        val state = NativeReliabilityFixtures.state()
        val consumed = NativeReliabilityFixtures.entry("2026-12-04")
        state.put("consumed", JSONArray(listOf(consumed.getString("id"))))
        maintain(state, NativeAlarmTimeline.TIMEZONE_CHANGED, "2026-12-04T08:00:00Z", london)
        assertEquals("2026-12-05", regular(state).first().getString("localDate"))
        assertTrue(state.array("consumedRegularDays").strings().contains("alarm:2026-12-04:9:0"))
    }

    @Test fun changingWallClockTimeAfterConsumedAlarmAllowsNewOccurrenceSameDate() {
        val state = NativeReliabilityFixtures.state()
        NativeAlarmTimeline.consume(state, NativeReliabilityFixtures.entry("2026-12-04", hour = 7), bucharest)
        assertFalse(NativeAlarmTimeline.isProtected(state, NativeReliabilityFixtures.entry("2026-12-04", hour = 9), bucharest))
    }

    @Test fun legacyConsumedIdDoesNotAcquireEditedAlarmsNewTimeDuringMigration() {
        val state = NativeReliabilityFixtures.state(hour = 9)
        val old = NativeReliabilityFixtures.entry("2026-12-04", hour = 7)
        state.put("consumed", JSONArray(listOf(old.getString("id"))))
        maintain(state, NativeAlarmTimeline.TIME_SET, "2026-12-04T06:00:00Z")
        assertEquals(ms("2026-12-04T07:00:00Z"), regular(state).first().getLong("fireAtMs"))
        assertTrue(state.array("consumedRegularDays").strings().contains("alarm:2026-12-04:7:0"))
    }

    @Test fun clockForwardMarksMissedWithoutAdvancingProgramAndKeepsNearDueActive() {
        val state = NativeReliabilityFixtures.state(hour = 7, firstDate = "2026-12-04")
        val runtime = state.getJSONObject("programs").getJSONObject("alarm")
        NativeSelectionProgram.advance(runtime, "ring", ms("2026-12-03T05:00:00Z"))
        val cursor = runtime.getInt("cursor")
        val missed = maintain(state, NativeAlarmTimeline.TIME_SET, "2026-12-06T05:00:30Z")
        assertEquals(listOf("2026-12-04", "2026-12-05"), missed.map { it.getString("localDate") })
        assertEquals("2026-12-06", state.array("active").getJSONObject(0).getString("localDate"))
        assertEquals("2026-12-07", regular(state).first().getString("localDate"))
        assertEquals(cursor, runtime.getInt("cursor"))
        assertEquals(1L, runtime.getJSONObject("state").getLong("activations"))
    }

    @Test fun disabledOneShotRetainsSnoozeWithoutExtendingOrChangingRuntime() {
        val state = NativeReliabilityFixtures.state()
        state.array("alarms").getJSONObject(0).put("enabled", false).getJSONObject("recurrence")
            .put("weekdays", JSONArray()).put("oneShotDate", "2026-12-04T00:00:00.000")
        val snooze = NativeReliabilityFixtures.entry("2026-12-04").put("id", "snooze:one-shot")
            .put("isSnooze", true).put("fireAtMs", ms("2026-12-04T09:05:00Z"))
        state.put("pending", JSONArray(listOf(snooze)))
        maintain(state, NativeAlarmTimeline.TIMEZONE_CHANGED, "2026-12-04T08:00:00Z", london)
        assertTrue(regular(state).isEmpty())
        assertEquals(ms("2026-12-04T09:05:00Z"), state.array("pending").getJSONObject(0).getLong("fireAtMs"))
        assertEquals(0, state.getJSONObject("programs").getJSONObject("alarm").getInt("cursor"))
    }

    @Test fun gapAndFoldUseFirstValidMinuteAndEarlierInstant() {
        val recurrence = NativeReliabilityFixtures.recurrence("Europe/Bucharest", 3).put("minute", 30)
        assertEquals(ms("2026-03-29T01:00:00Z"), NativeAlarmTimeline.resolveLocal(LocalDate.parse("2026-03-29"), recurrence))
        assertEquals(ms("2026-10-25T00:30:00Z"), NativeAlarmTimeline.resolveLocal(LocalDate.parse("2026-10-25"), recurrence))
    }

    @Test fun repeatReconcileIsIdempotentAndDoesNotBumpRevision() {
        val state = NativeReliabilityFixtures.state()
        maintain(state, "app_resume", "2026-12-04T08:00:00Z")
        val before = NativeStateRevision.snapshot(state)
        maintain(state, "app_resume", "2026-12-04T08:00:00Z")
        assertFalse(NativeStateRevision.advanceIfChanged(state, before))
        assertEquals(0L, NativeStateRevision.current(state))
    }
}
