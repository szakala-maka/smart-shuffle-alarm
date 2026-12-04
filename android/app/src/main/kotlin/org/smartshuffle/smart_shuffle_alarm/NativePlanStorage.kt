package org.smartshuffle.smart_shuffle_alarm

import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.IOException

/**
 * Android-free storage/migration policy, tested with real files and injected DP atomic IO.
 * Production delegates DP reads/writes to android.util.AtomicFile; no second atomic protocol.
 */
internal class NativePlanStorage(
    private val readDevice: () -> ByteArray?,
    private val writeDevice: (ByteArray) -> Unit,
    private val userUnlocked: () -> Boolean,
    private val legacyFile: () -> File
) {
    fun read(): JSONObject {
        readDevice()?.let { return parse(it) }
        if (!userUnlocked()) return emptyState()
        val source = legacyFile()
        // AtomicFile.openRead gives an old .bak precedence over the base, even when both exist.
        // Read it without renaming/deleting anything in CE until the DP copy is verified.
        val backup = File(source.path + ".bak")
        val bytes = when {
            backup.exists() -> backup.readBytes()
            source.exists() -> source.readBytes()
            else -> return emptyState()
        }
        val state = parse(bytes) // A malformed legacy plan is an error, never a new empty plan.
        writeDevice(bytes)
        val committed = readDevice() ?: throw IOException("Device-protected plan missing after migration")
        parse(committed)
        if (!committed.contentEquals(bytes)) {
            throw IOException("Device-protected plan differs after migration")
        }
        // Delete only after an exact, parseable DP read-back. If cleanup is interrupted/fails,
        // DP remains authoritative on the next read; a stale CE copy cannot overwrite it.
        source.delete()
        backup.delete()
        File(source.path + ".new").delete()
        return state
    }

    fun write(state: JSONObject, allowEmptyLockedPlan: Boolean = false) {
        // An upgraded app may receive LOCKED_BOOT_COMPLETED before its legacy CE plan is
        // available. Do not let an empty reconcile create a DP file that masks that plan.
        // An explicit complete schedule publication may intentionally clear all plans. That
        // publication must persist its revision even when it happens to contain no entries.
        if (!allowEmptyLockedPlan && !userUnlocked() && readDevice() == null && isEmpty(state)) return
        writeDevice(state.toString().toByteArray(Charsets.UTF_8))
    }

    private fun isEmpty(state: JSONObject): Boolean =
        listOf("pending", "active", "alarms", "events", "consumed", "consumedRegularDays").all {
            (state.optJSONArray(it)?.length() ?: 0) == 0
        } && listOf("programs", "osSchedules").all { (state.optJSONObject(it)?.length() ?: 0) == 0 }

    private fun parse(bytes: ByteArray) = JSONObject(bytes.toString(Charsets.UTF_8))

    private fun emptyState() = JSONObject().put("version", 1).put("nativeRevision", 0L)
        .put("pending", JSONArray()).put("active", JSONArray()).put("alarms", JSONArray())
        .put("events", JSONArray()).put("consumed", JSONArray()).put("programs", JSONObject())
        .put("osSchedules", JSONObject())
}
