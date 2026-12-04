package org.smartshuffle.smart_shuffle_alarm

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException
import java.time.ZoneId

class NativePlanStorageTest {
    @get:Rule val folder = TemporaryFolder()
    private val device get() = File(folder.root, "dp/native_alarm_plan_v1.json")
    private val legacy get() = File(folder.root, "ce/native_alarm_plan_v1.json")
    private fun seed(file: File, bytes: ByteArray) {
        file.parentFile.mkdirs()
        file.writeBytes(bytes)
    }
    private fun seed(file: File, value: String) = seed(file, value.toByteArray(Charsets.UTF_8))
    private fun deviceBytes(): ByteArray? = if (device.exists()) device.readBytes() else null
    private fun storage(
        unlocked: () -> Boolean = { true },
        read: () -> ByteArray? = { deviceBytes() },
        write: (ByteArray) -> Unit = { seed(device, it) },
        legacyPath: () -> File = { legacy }
    ) = NativePlanStorage(read, write, unlocked, legacyPath)

    @Test fun lockedMissingPlanNeverResolvesCeOrPublishesAnEmptyReconcile() {
        val store = storage(unlocked = { false }, legacyPath = { error("CE accessed while locked") },
            write = { error("Empty DP write would mask an upgrade's legacy plan") })
        val state = store.read()
        assertEquals(0L, state.getLong("nativeRevision"))
        val before = NativeStateRevision.snapshot(state)
        NativeAlarmTimeline.maintain(state, "android.intent.action.LOCKED_BOOT_COMPLETED", 1_000L,
            ZoneId.of("UTC")) { error("An empty plan has no missed occurrences") }
        NativeStateRevision.advanceIfChanged(state, before)
        store.write(state.put("schedulingErrors", JSONArray()))
        assertFalse(device.exists())
    }

    @Test fun explicitEmptyLockedPublicationStillPersistsItsRevision() {
        val store = storage(unlocked = { false }, legacyPath = { error("CE accessed while locked") })
        val state = store.read()
        assertTrue(NativeStateRevision.publish(state, mapOf("expectedRevision" to 0L)) { })
        store.write(state, allowEmptyLockedPlan = true)
        val published = store.read()
        assertEquals(1L, published.getLong("nativeRevision"))
        assertFalse(NativeStateRevision.publish(published, mapOf("expectedRevision" to 0L)) {
            error("A stale locked publication must not mutate")
        })
    }

    @Test fun legacyMigrationWaitsForUnlockThenPreservesEveryStateFieldAndRevision() {
        var unlocked = false
        val expected = NativeReliabilityFixtures.state().put("version", 1).put("nativeRevision", 23L)
        val snooze = expected.getJSONArray("pending").getJSONObject(0).copyJson()
            .put("id", "snooze:original").put("originId", "original").put("isSnooze", true)
        expected.put("pending", JSONArray(listOf(snooze)))
        expected.getJSONArray("alarms").getJSONObject(0).put("enabled", false)
        expected.put("events", JSONArray(listOf(JSONObject().put("id", "unacked").put("type", "fallback")
            .put("actualSoundId", "fallback").put("retainedShuffleState", JSONObject().put("cursor", 4)))))
        val bytes = expected.toString().toByteArray(Charsets.UTF_8)
        seed(legacy, bytes)
        val store = storage(unlocked = { unlocked })
        assertEquals(0, store.read().getJSONArray("pending").length())
        assertTrue(legacy.exists())
        unlocked = true
        val migrated = store.read()
        assertEquals(23L, migrated.getLong("nativeRevision"))
        assertEquals(codecValue(expected.copyJson()), codecValue(migrated))
        assertArrayEquals(bytes, device.readBytes())
        assertFalse(legacy.exists())
        assertEquals(codecValue(expected.copyJson()), codecValue(store.read()))
    }

    @Test fun sourceAndAllAtomicCompanionsSurviveUntilExactReadBack() {
        seed(legacy, """{"nativeRevision":8,"events":[{"id":"base"}]}""")
        val backup = File(legacy.path + ".bak")
        seed(backup, """{"nativeRevision":7,"events":[{"id":"backup"}]}""")
        val temporary = File(legacy.path + ".new")
        seed(temporary, "interrupted")
        var reads = 0
        val store = storage(
            read = {
                reads++
                if (reads > 1) {
                    assertTrue(legacy.exists())
                    assertTrue(backup.exists())
                    assertTrue(temporary.exists())
                }
                deviceBytes()
            },
            write = {
                assertTrue(legacy.exists())
                assertTrue(backup.exists())
                assertTrue(temporary.exists())
                seed(device, it)
            }
        )
        // Legacy AtomicFile gives .bak precedence, including when a partial base still exists.
        assertEquals(7L, store.read().getLong("nativeRevision"))
        assertEquals("backup", JSONObject(device.readText()).getJSONArray("events").getJSONObject(0).getString("id"))
        assertFalse(legacy.exists())
        assertFalse(backup.exists())
        assertFalse(temporary.exists())
    }

    @Test fun backupOnlyLegacyPlanIsRecoveredWithoutChangingRevision() {
        val backup = File(legacy.path + ".bak")
        seed(backup, """{"nativeRevision":12,"programs":{"alarm":{"cursor":17}}}""")
        val actual = storage().read()
        assertEquals(12L, actual.getLong("nativeRevision"))
        assertEquals(17, actual.getJSONObject("programs").getJSONObject("alarm").getInt("cursor"))
        assertFalse(backup.exists())
        assertTrue(device.exists())
    }

    @Test fun orphanedNewFileIsNeverMistakenForCommittedLegacyState() {
        seed(File(legacy.path + ".new"), """{"nativeRevision":99}""")
        assertEquals(0L, storage().read().getLong("nativeRevision"))
        assertFalse(device.exists())
        assertTrue(File(legacy.path + ".new").exists())
    }

    @Test fun malformedLegacyBackupRetainsBothSourcesAndDoesNotPublish() {
        seed(legacy, """{"nativeRevision":8}""")
        val backup = File(legacy.path + ".bak")
        seed(backup, "broken JSON")
        assertThrows(Exception::class.java) { storage().read() }
        assertFalse(device.exists())
        assertEquals("""{"nativeRevision":8}""", legacy.readText())
        assertEquals("broken JSON", backup.readText())
    }

    @Test fun failedAtomicPublicationLeavesLegacyAndBackupForRetry() {
        val backup = File(legacy.path + ".bak")
        seed(backup, """{"nativeRevision":14}""")
        assertThrows(IOException::class.java) {
            storage(write = { throw IOException("injected full disk") }).read()
        }
        assertFalse(device.exists())
        assertTrue(backup.exists())
        assertEquals(14L, storage().read().getLong("nativeRevision"))
    }

    @Test fun missingReadBackDoesNotDeleteLegacy() {
        seed(legacy, """{"nativeRevision":6}""")
        assertThrows(IOException::class.java) { storage(read = { null }, write = { }).read() }
        assertTrue(legacy.exists())
    }

    @Test fun mismatchedReadBackDoesNotDeleteLegacy() {
        seed(legacy, """{"nativeRevision":6}""")
        assertThrows(IOException::class.java) {
            storage(write = { seed(device, """{"nativeRevision":1}""") }).read()
        }
        assertTrue(legacy.exists())
        assertEquals(6L, JSONObject(legacy.readText()).getLong("nativeRevision"))
    }

    @Test fun malformedReadBackDoesNotDeleteLegacy() {
        seed(legacy, """{"nativeRevision":6}""")
        assertThrows(Exception::class.java) {
            storage(write = { seed(device, "truncated") }).read()
        }
        assertTrue(legacy.exists())
    }

    @Test fun existingDpAlwaysWinsWithoutResolvingLegacy() {
        seed(device, """{"nativeRevision":24}""")
        val store = storage(legacyPath = { error("A DP plan must not consult stale CE data") })
        assertEquals(24L, store.read().getLong("nativeRevision"))
    }

    @Test fun corruptedDpIsNotReplacedByOtherwiseValidLegacy() {
        seed(device, "corrupt")
        seed(legacy, """{"nativeRevision":6}""")
        assertThrows(Exception::class.java) { storage().read() }
        assertEquals("corrupt", device.readText())
        assertTrue(legacy.exists())
    }

    @Test fun lockedFixtureCanPublishAndReadARealPlanWithoutResolvingCe() {
        val store = storage(unlocked = { false }, legacyPath = { error("CE accessed while locked") })
        val state = store.read().put("pending", JSONArray(listOf(JSONObject().put("id", "fixture"))))
        store.write(state)
        assertEquals("fixture", store.read().getJSONArray("pending").getJSONObject(0).getString("id"))
    }

    @Test fun dpReadFailureDoesNotFallBackToLegacyOrAnEmptyState() {
        seed(legacy, """{"nativeRevision":6}""")
        assertThrows(IOException::class.java) {
            storage(read = { throw IOException("injected read failure") }).read()
        }
        assertTrue(legacy.exists())
        assertFalse(device.exists())
    }
}
