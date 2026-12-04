package org.smartshuffle.smart_shuffle_alarm

import org.junit.Assert.*
import org.junit.Test

class NativeRingAudioPolicyTest {
    private val packageName = "org.smartshuffle.smart_shuffle_alarm"
    private val apk = listOf("asset:///sounds/fallback.wav", "flutter-asset://sounds/fallback.wav",
        "assets/sounds/fallback.wav", "android.resource://$packageName/raw/alarm")
    private val custom = listOf("/data/user/0/$packageName/files/imported.wav",
        "file:///data/user/0/$packageName/files/imported.wav", "content://custom.provider/alarm",
        "android.resource://other.package/raw/alarm")

    @Test fun lockedBootSkipsCeFilesAndProvidersButKeepsApkAssetsInOrder() {
        assertEquals(apk, NativeRingAudioPolicy.availableCandidates(custom + apk, false, packageName))
    }

    @Test fun firstUnlockRestoresOriginalCustomCandidateOrder() {
        val original = custom + apk
        assertEquals(original, NativeRingAudioPolicy.availableCandidates(original, true, packageName))
    }
}
