package org.smartshuffle.smart_shuffle_alarm

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference

class NativeStateRevisionTest {
    private val now = Instant.parse("2026-12-04T08:00:00Z").toEpochMilli()
    private fun state() = NativeReliabilityFixtures.state().put("nativeRevision", 0L)

    @Test fun reservationBetweenReplayAndScheduleRejectsStaleProgramBeforeMutation() {
        val state = state()
        val replayRevision = NativeStateRevision.current(state)
        val staleProgram = state.getJSONObject("programs").getJSONObject("alarm").getJSONObject("program").copyJson()
        val before = NativeStateRevision.snapshot(state)
        // playbackEntry reserves a selection before any ring event is available to replay.
        NativeSelectionProgram.advance(state.getJSONObject("programs").getJSONObject("alarm"), "ring", now)
        assertTrue(NativeStateRevision.advanceIfChanged(state, before))
        val reserved = state.toString()
        val accepted = NativeStateRevision.publish(state, mapOf("expectedRevision" to replayRevision)) {
            state.put("programs", JSONObject().put("alarm", NativeSelectionProgram.initialize(staleProgram)))
            state.put("pending", JSONArray())
        }
        assertFalse(accepted)
        assertEquals(reserved, state.toString())
        assertEquals(1L, state.getJSONObject("programs").getJSONObject("alarm").getJSONObject("state").getLong("activations"))
    }

    @Test fun fallbackAndLaterActionsInvalidatePreviouslyReadRevision() {
        for (transition in listOf("fallback", "snooze", "dismiss", "manual", "fire", "reconcile")) {
            val state = state()
            val runtime = state.getJSONObject("programs").getJSONObject("alarm")
            NativeSelectionProgram.advance(runtime, "ring", now)
            val entry = NativeReliabilityFixtures.entry("2026-12-04")
            NativeSelectionProgram.attach(entry, runtime)
            state.put("active", JSONArray(listOf(entry)))
            val before = NativeStateRevision.snapshot(state)
            when (transition) {
                "fallback" -> NativeSelectionProgram.recordPlayback(entry, runtime, "file:///b.wav")
                "snooze" -> {
                    state.put("active", JSONArray())
                    state.array("pending").put(entry.copyJson().put("id", "snooze:new").put("isSnooze", true))
                }
                "dismiss" -> {
                    NativeSelectionProgram.advance(runtime, "dismiss", now)
                    state.put("active", JSONArray())
                }
                "manual" -> NativeSelectionProgram.advance(runtime, "manual", now)
                "fire" -> NativeAlarmTimeline.consume(state, state.array("pending").getJSONObject(0))
                "reconcile" -> NativeAlarmTimeline.maintain(state, NativeAlarmTimeline.TIME_SET, now,
                    java.time.ZoneId.of("Europe/Bucharest")) { }
            }
            assertTrue("transition $transition", NativeStateRevision.advanceIfChanged(state, before))
            val after = codecValue(state)
            assertFalse(NativeStateRevision.publish(state, mapOf("expectedRevision" to 0L)) {
                error("Stale schedule must not even validate its entries")
            })
            assertEquals(after, codecValue(state))
        }
    }

    @Test fun conflictSkipsEvenInvalidReplacementAndPreservesEventsAndOsTargets() {
        val state = state().put("nativeRevision", 9L)
            .put("events", JSONArray(listOf(JSONObject().put("id", "unacked"))))
            .put("osSchedules", JSONObject().put("alarm", "target"))
        val before = state.toString()
        assertFalse(NativeStateRevision.publish(state, mapOf("expectedRevision" to 8L)) {
            error("Invalid entries would fail only if mutation were reached")
        })
        assertEquals(before, state.toString())
    }

    @Test fun retryWithCurrentRevisionPublishesExactlyOnceAndLegacyRemainsAccepted() {
        val state = state().put("nativeRevision", 4L)
        assertFalse(NativeStateRevision.publish(state, mapOf("expectedRevision" to 3L)) { error("stale") })
        assertTrue(NativeStateRevision.publish(state, mapOf("expectedRevision" to 4L)) {
            state.put("pending", JSONArray())
        })
        assertEquals(5L, NativeStateRevision.current(state))
        assertTrue(NativeStateRevision.publish(state, emptyMap<String, Any>()) { state.put("pending", JSONArray()) })
        assertEquals(6L, NativeStateRevision.current(state))
    }

    @Test fun simultaneousPublishersWithOneRevisionHaveOneWinner() {
        val state = state()
        val ready = CountDownLatch(2)
        val release = CountDownLatch(1)
        val accepted = AtomicInteger()
        val failure = AtomicReference<Throwable?>()
        val threads = (1..2).map {
            Thread {
                try {
                    ready.countDown()
                    check(release.await(5, TimeUnit.SECONDS))
                    if (NativeStateRevision.publish(state, mapOf("expectedRevision" to 0L)) {
                        NativeSelectionProgram.advance(state.getJSONObject("programs").getJSONObject("alarm"), "ring", now)
                    }) accepted.incrementAndGet()
                } catch (error: Throwable) { failure.compareAndSet(null, error) }
            }.apply { start() }
        }
        assertTrue(ready.await(5, TimeUnit.SECONDS))
        release.countDown()
        threads.forEach { it.join(5000); assertFalse(it.isAlive) }
        failure.get()?.let { throw AssertionError(it) }
        assertEquals(1, accepted.get())
        assertEquals(1L, NativeStateRevision.current(state))
        assertEquals(1L, state.getJSONObject("programs").getJSONObject("alarm").getJSONObject("state").getLong("activations"))
    }

    @Test fun readSnapshotsAndDuplicateBehaviorDoNotAdvanceRevision() {
        val state = state()
        val before = NativeStateRevision.snapshot(state)
        codecValue(state)
        state.put("osSchedules", JSONObject().put("alarm", "same-behavior"))
        state.put("schedulingErrors", JSONArray())
        assertFalse(NativeStateRevision.advanceIfChanged(state, before))
        assertEquals(0L, NativeStateRevision.current(state))
        val restored = JSONObject(state.toString())
        assertEquals(0L, NativeStateRevision.current(restored))
        assertEquals(0L, NativeStateRevision.current(JSONObject()))
    }

    @Test fun invalidPreconditionCannotRunPublication() {
        for (expected in listOf(-1L, 0.5, "0", true)) {
            val state = state()
            val before = state.toString()
            try {
                NativeStateRevision.publish(state, mapOf("expectedRevision" to expected)) { error("must not run") }
                fail("Expected invalid precondition to fail: $expected")
            } catch (_: IllegalArgumentException) { }
            assertEquals(before, state.toString())
        }
    }
}
