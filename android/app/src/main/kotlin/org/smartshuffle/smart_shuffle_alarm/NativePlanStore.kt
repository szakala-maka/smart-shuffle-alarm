package org.smartshuffle.smart_shuffle_alarm

import android.content.Context
import android.os.UserManager
import android.util.AtomicFile
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException

/** One device-protected, atomically replaced native snapshot. Never depends on Flutter. */
internal class NativePlanStore(context: Context) {
    private val app = context.applicationContext
    private val deviceContext = app.createDeviceProtectedStorageContext()
    private val file = AtomicFile(File(deviceContext.filesDir, FILE_NAME))
    private val storage = NativePlanStorage(
        readDevice = { readOrNull(file) },
        writeDevice = { bytes -> writeAtomic(file, bytes) },
        userUnlocked = { app.getSystemService(UserManager::class.java).isUserUnlocked },
        // Resolve CE only after isUserUnlocked. The application keeps its default CE dataDir
        // (defaultToDeviceProtectedStorage is false); a receiver's DP Context does not change it.
        legacyFile = { File(File(app.applicationInfo.dataDir, "files"), FILE_NAME) }
    )

    fun read(): JSONObject = storage.read()

    fun write(state: JSONObject, allowEmptyLockedPlan: Boolean = false) {
        storage.write(state, allowEmptyLockedPlan)
        // Pass the committed snapshot: rendering must never call back into persistence.
        AlarmWidgetProvider.refresh(app, state)
    }

    val devicePlanPath: String get() = file.baseFile.absolutePath

    companion object {
        const val FILE_NAME = "native_alarm_plan_v1.json"

        private fun readOrNull(file: AtomicFile): ByteArray? = try {
            file.openRead().use { it.readBytes() }
        } catch (error: FileNotFoundException) {
            // Permission failures/directories must not masquerade as an absent plan.
            if (file.baseFile.exists() || File(file.baseFile.path + ".bak").exists()) throw error
            null
        }

        private fun writeAtomic(file: AtomicFile, bytes: ByteArray) {
            val stream = file.startWrite()
            try {
                stream.write(bytes)
                file.finishWrite(stream)
            } catch (error: Throwable) {
                file.failWrite(stream)
                throw error
            }
        }
    }
}
