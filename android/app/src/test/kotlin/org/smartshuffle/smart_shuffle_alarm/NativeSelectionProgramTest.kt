package org.smartshuffle.smart_shuffle_alarm

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant
import java.time.ZoneId

class NativeSelectionProgramTest {
    private val morning = Instant.parse("2026-12-04T08:00:00Z").toEpochMilli()
    private fun state(current: String? = null, activations: Int = 0) = JSONObject()
        .put("currentSoundId", current ?: JSONObject.NULL).put("bag", JSONArray())
        .put("knownPool", JSONArray(listOf("a", "b", "c")))
        .put("lastDayKey", JSONObject.NULL).put("activations", activations)
    private fun choice(sound: String, index: Int) = JSONObject()
        .put("soundId", sound).put("index", index)
        .put("soundUris", JSONArray(listOf("file:///$sound.wav", "asset:///sounds/fallback.wav")))
        .put("state", state(sound))
    private fun runtime(frequency: String, everyN: Int = 3, initial: String? = null,
                        activations: Int = 0, daily: Boolean = false): JSONObject {
        val program = JSONObject().put("version", 1).put("id", "test-program")
            .put("frequency", frequency).put("everyN", everyN).put("timeZone", "UTC")
            .put("mode", if (daily) "daily" else "sequential")
            .put("initialState", state(initial, activations))
            .put("initialSoundUris", JSONArray(if (initial == null) emptyList() else listOf("file:///$initial.wav")))
            .put("choices", JSONArray(listOf(choice("a", 0), choice("b", 1), choice("c", 2))))
            .put("dailyChoices", JSONObject().put("2026-12-4", choice("c", 0))
                .put("2026-12-5", choice("a", 1)))
            .put("sounds", JSONObject().put("file:///a.wav", "a")
                .put("file:///b.wav", "b").put("file:///c.wav", "c"))
        NativeSelectionProgram.validate(program)
        return NativeSelectionProgram.initialize(program)
    }
    private fun step(runtime: JSONObject, trigger: String, at: Long = morning): JSONObject =
        NativeSelectionProgram.advance(runtime, trigger, at)

    @Test fun ringCountsScheduledAndSnoozePlayback() {
        val runtime = runtime("ring")
        assertEquals("a", step(runtime, "ring").getString("selectedSoundId"))
        assertEquals("b", step(runtime, "snooze").getString("selectedSoundId"))
        val third = step(runtime, "ring")
        assertEquals("c", third.getString("selectedSoundId"))
        assertEquals(3L, third.getLong("activation"))
        assertEquals(2, third.getInt("programIndex"))
    }

    @Test fun snoozeFrequencyHoldsAcrossRegularOccurrences() {
        val runtime = runtime("snooze")
        assertEquals("a", step(runtime, "ring").getString("selectedSoundId"))
        assertEquals("a", step(runtime, "ring").getString("selectedSoundId"))
        assertEquals("b", step(runtime, "snooze").getString("selectedSoundId"))
        assertEquals("b", step(runtime, "ring").getString("selectedSoundId"))
    }

    @Test fun dismissalSelectsNextWithoutCountingActivation() {
        val runtime = runtime("dismiss")
        step(runtime, "ring")
        val dismissed = step(runtime, "dismiss")
        assertEquals("b", dismissed.getString("selectedSoundId"))
        assertEquals(1L, dismissed.getLong("activation"))
        assertEquals("b", step(runtime, "ring").getString("selectedSoundId"))
    }

    @Test fun manualHoldsInitializedSoundUntilExplicitAction() {
        val runtime = runtime("manual", initial = "c")
        assertEquals("c", step(runtime, "ring").getString("selectedSoundId"))
        assertEquals(-1, runtime.getInt("programIndex"))
        assertEquals("c", step(runtime, "snooze").getString("selectedSoundId"))
        assertEquals("a", step(runtime, "manual").getString("selectedSoundId"))
        assertEquals(2L, runtime.getJSONObject("state").getLong("activations"))
    }

    @Test fun everyNUsesActualRingAndSnoozeCount() {
        val runtime = runtime("activations")
        assertEquals(listOf("a", "a", "a", "b", "b", "b", "c"),
            listOf("ring", "snooze", "ring", "snooze", "snooze", "ring", "ring")
                .map { step(runtime, it).getString("selectedSoundId") })
        assertEquals(7L, runtime.getJSONObject("state").getLong("activations"))
    }

    @Test fun everyNContinuesConfirmedActivationOffset() {
        val runtime = runtime("activations", initial = "c", activations = 2)
        assertEquals("c", step(runtime, "snooze").getString("selectedSoundId"))
        assertEquals("a", step(runtime, "ring").getString("selectedSoundId"))
        assertEquals(4L, runtime.getJSONObject("state").getLong("activations"))
    }

    @Test fun dayUsesLocalMidnightAndDoesNotConsumeSkippedDates() {
        val runtime = runtime("day")
        runtime.getJSONObject("program").put("timeZone", "Europe/Bucharest")
        val before = Instant.parse("2026-12-04T21:59:00Z").toEpochMilli()
        assertEquals("a", step(runtime, "ring", before).getString("selectedSoundId"))
        assertEquals("a", step(runtime, "snooze", before + 30_000).getString("selectedSoundId"))
        assertEquals("b", step(runtime, "snooze", before + 120_000).getString("selectedSoundId"))
        assertEquals("c", step(runtime, "ring", before + 7 * 86400_000L).getString("selectedSoundId"))
    }

    @Test fun dailyModeMapsActualDateDespiteExtraSnoozesOrMissedDays() {
        val runtime = runtime("ring", daily = true)
        assertEquals("c", step(runtime, "ring").getString("selectedSoundId"))
        assertEquals("c", step(runtime, "snooze").getString("selectedSoundId"))
        val tomorrow = step(runtime, "snooze", morning + 86400_000L)
        assertEquals("a", tomorrow.getString("selectedSoundId"))
        assertEquals(1, tomorrow.getInt("programIndex"))
        assertFalse(tomorrow.getBoolean("programExhausted"))
    }

    @Test fun dailyHorizonHoldsLocalChainAfterClockJump() {
        val runtime = runtime("ring", daily = true)
        step(runtime, "ring")
        val exhausted = step(runtime, "ring", morning + 3 * 86400_000L)
        assertTrue(exhausted.getBoolean("programExhausted"))
        assertEquals("c", exhausted.getString("selectedSoundId"))
        assertEquals("file:///c.wav", runtime.array("soundUris").getString(0))
    }

    @Test fun exhaustedTapeHoldsLastChoiceWithoutWrapping() {
        val runtime = runtime("ring")
        repeat(3) { step(runtime, "ring") }
        val fourth = step(runtime, "snooze")
        assertTrue(fourth.getBoolean("programExhausted"))
        assertEquals("c", fourth.getString("selectedSoundId"))
        assertEquals(4L, fourth.getLong("activation"))
        assertEquals(0, NativeSelectionProgram.status(runtime).getInt("remainingChoices"))
    }

    @Test fun persistedRuntimeContinuesWithoutResetAndSnapshotsDoNotAlias() {
        val runtime = runtime("ring")
        val first = step(runtime, "ring")
        val restored = JSONObject(runtime.toString())
        assertEquals("b", step(restored, "snooze").getString("selectedSoundId"))
        assertEquals("a", first.getJSONObject("shuffleState").getString("currentSoundId"))
        assertEquals(1L, first.getJSONObject("shuffleState").getLong("activations"))
        val entry = JSONObject()
        NativeSelectionProgram.attach(entry, restored)
        step(restored, "ring")
        assertEquals("b", entry.getJSONObject("shuffleState").getString("currentSoundId"))
    }

    @Test fun everyFrequencyInitializesAndManualAlwaysRequestsSelection() {
        for (frequency in NativeSelectionProgram.frequencies) {
            val runtime = runtime(frequency)
            assertEquals("a", step(runtime, "ring").getString("selectedSoundId"))
            assertEquals("b", step(runtime, "manual").getString("selectedSoundId"))
            assertEquals(1L, runtime.getJSONObject("state").getLong("activations"))
        }
    }

    @Test fun unchangedScheduleKeepsCursorCountersAndHeldSound() {
        val runtime = runtime("snooze")
        step(runtime, "ring")
        step(runtime, "snooze")
        val preserved = NativeSelectionProgram.reconcile(runtime,
            JSONObject(runtime.getJSONObject("program").toString()))
        assertSame(runtime, preserved)
        assertEquals(2L, preserved.getJSONObject("state").getLong("activations"))
        assertEquals("b", step(preserved, "ring").getString("selectedSoundId"))
        assertEquals("c", step(preserved, "snooze").getString("selectedSoundId"))
    }

    @Test fun changedProgramWithSameIdDoesNotReuseObsoleteState() {
        val runtime = runtime("ring")
        step(runtime, "ring")
        val changed = runtime.getJSONObject("program").copyJson().put("everyN", 7)
        val replacement = NativeSelectionProgram.reconcile(runtime, changed)
        assertNotSame(runtime, replacement)
        assertEquals(0, replacement.getInt("cursor"))
        assertEquals(0L, replacement.getJSONObject("state").getLong("activations"))
    }

    @Test fun fallbackReportsActualIdentityAndKeepsConsumedProgramIndex() {
        val runtime = runtime("ring")
        step(runtime, "ring")
        val entry = JSONObject()
        NativeSelectionProgram.attach(entry, runtime)
        NativeSelectionProgram.recordPlayback(entry, runtime, "file:///b.wav")
        assertEquals("a", entry.getString("selectedSoundId"))
        assertEquals("b", entry.getString("actualSoundId"))
        assertEquals("b", entry.getJSONObject("shuffleState").getString("currentSoundId"))
        assertEquals("b", runtime.getJSONObject("state").getString("currentSoundId"))
        assertEquals(0, entry.getInt("programIndex"))
        assertEquals(1L, entry.getLong("activation"))
    }

    @Test fun playbackFromOldProgramStillReportsActualSoundAfterReplacement() {
        val runtime = runtime("ring")
        step(runtime, "ring")
        val entry = JSONObject()
        NativeSelectionProgram.attach(entry, runtime)
        val replacement = this.runtime("manual", initial = "c")
        replacement.getJSONObject("program").put("id", "replacement")
        NativeSelectionProgram.recordPlayback(entry, replacement, "file:///b.wav")
        assertEquals("b", entry.getString("actualSoundId"))
        assertEquals("c", replacement.getJSONObject("state").getString("currentSoundId"))
    }

    @Test fun delayedFallbackDoesNotUndoLaterManualSelection() {
        val runtime = runtime("manual")
        step(runtime, "ring")
        val entry = JSONObject()
        NativeSelectionProgram.attach(entry, runtime)
        step(runtime, "manual")
        NativeSelectionProgram.recordPlayback(entry, runtime, "native-fallback://self-made")
        assertEquals("native-fallback", entry.getString("actualSoundId"))
        assertEquals("b", runtime.getJSONObject("state").getString("currentSoundId"))
    }

    @Test fun localDailyPolicyUsesCurrentDeviceDateWhileExplicitZoneStaysFixed() {
        val before = Instant.parse("2026-12-04T21:30:00Z").toEpochMilli()
        val after = Instant.parse("2026-12-04T22:30:00Z").toEpochMilli()
        for (policy in listOf("local", "system", "Europe/Bucharest")) {
            val program = NativeReliabilityFixtures.program("day", daily = true)
            val definition = JSONObject().put("recurrence", NativeReliabilityFixtures.recurrence(policy))
            NativeAlarmTimeline.applyProgramPolicy(program, definition)
            NativeSelectionProgram.validate(program)
            val runtime = NativeSelectionProgram.initialize(program)
            NativeSelectionProgram.advance(runtime, "ring", before, ZoneId.of("Europe/Bucharest"))
            val next = NativeSelectionProgram.advance(runtime, "snooze", after, ZoneId.of("Europe/London"))
            assertEquals(if (policy == "Europe/Bucharest") "b" else "a", next.getString("selectedSoundId"))
            assertEquals(if (policy == "Europe/Bucharest") "2026-12-5" else "2026-12-4",
                next.getJSONObject("shuffleState").getString("lastDayKey"))
            assertEquals(2L, next.getLong("activation"))
        }
    }

    @Test fun latePlaybackEventSeparatesActualConsumptionFromNewerRetainedManualState() {
        val runtime = runtime("manual")
        step(runtime, "ring")
        val entry = JSONObject()
        NativeSelectionProgram.attach(entry, runtime)
        step(runtime, "manual")
        NativeSelectionProgram.recordPlayback(entry, runtime, "native-fallback://self-made")
        val event = JSONObject().put("shuffleState", entry.getJSONObject("shuffleState").copyJson())
            .put("actualSoundId", entry.getString("actualSoundId"))
        NativeSelectionProgram.attachRetainedState(event, runtime)
        assertEquals("native-fallback", event.getJSONObject("shuffleState").getString("currentSoundId"))
        assertEquals("b", event.getJSONObject("retainedShuffleState").getString("currentSoundId"))
        step(runtime, "manual")
        assertEquals("b", event.getJSONObject("retainedShuffleState").getString("currentSoundId"))
        assertEquals("c", runtime.getJSONObject("state").getString("currentSoundId"))
    }

    @Test fun oldPlaybackEventRetainsNewProgramStateAfterReplacement() {
        val old = runtime("ring")
        step(old, "ring")
        val entry = JSONObject()
        NativeSelectionProgram.attach(entry, old)
        val replacement = runtime("manual", initial = "c", activations = 6)
        replacement.getJSONObject("program").put("id", "replacement")
        NativeSelectionProgram.recordPlayback(entry, replacement, "file:///b.wav")
        val event = JSONObject()
        NativeSelectionProgram.attachRetainedState(event, replacement)
        assertEquals("b", entry.getString("actualSoundId"))
        assertEquals("c", event.getJSONObject("retainedShuffleState").getString("currentSoundId"))
        assertEquals(6L, event.getJSONObject("retainedShuffleState").getLong("activations"))
    }
}
