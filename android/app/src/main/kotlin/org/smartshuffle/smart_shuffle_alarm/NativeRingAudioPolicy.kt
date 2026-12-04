package org.smartshuffle.smart_shuffle_alarm

/** Before first unlock, attempt APK audio only; private imports/content providers stay in CE. */
internal object NativeRingAudioPolicy {
    fun availableCandidates(candidates: List<String>, userUnlocked: Boolean, packageName: String): List<String> {
        if (userUnlocked) return candidates
        return candidates.filter {
            it.startsWith("asset://") || it.startsWith("flutter-asset://") || it.startsWith("assets/") ||
                it.startsWith("android.resource://$packageName/")
        }
    }
}
