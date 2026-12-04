package org.smartshuffle.smart_shuffle_alarm

import android.content.Context
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException

/** One credential-protected, atomically replaced native snapshot. Never depends on Flutter. */
internal class NativePlanStore(context: Context) {
    private val file = AtomicFile(File(context.filesDir, "native_alarm_plan_v1.json"))

    fun read(): JSONObject = try {
        file.openRead().use { JSONObject(it.readBytes().toString(Charsets.UTF_8)) }
    } catch (_: FileNotFoundException) {
        JSONObject().put("version", 1).put("pending", JSONArray())
            .put("active", JSONArray()).put("alarms", JSONArray())
            .put("events", JSONArray()).put("consumed", JSONArray())
            .put("programs", JSONObject())
            .put("osSchedules", JSONObject())
    }

    fun write(state: JSONObject) {
        val stream = file.startWrite()
        try {
            stream.write(state.toString().toByteArray(Charsets.UTF_8))
            file.finishWrite(stream)
        } catch (error: Throwable) {
            file.failWrite(stream)
            throw error
        }
    }
}

