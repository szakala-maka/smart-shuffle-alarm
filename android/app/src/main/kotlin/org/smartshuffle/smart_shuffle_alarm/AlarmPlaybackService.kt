package org.smartshuffle.smart_shuffle_alarm

import android.app.Notification
import android.app.ActivityOptions
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.UserManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.util.Log
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.sin

/** Ring-time audio is native, looping and on USAGE_ALARM, with no network dependency. */
class AlarmPlaybackService : Service() {
    private val deviceProtectedContext by lazy { applicationContext.createDeviceProtectedStorageContext() }
    private val handler = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null
    private var currentId: String? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var focus: AudioFocusRequest? = null
    private var vibrator: Vibrator? = null
    private var generation = 0
    private var candidates: List<String> = emptyList()
    private var candidateIndex = 0
    private var playingEntry: JSONObject? = null
    private val audioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build()

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(AlarmEngine.NOTIFICATION_CHANNEL, "Ringing alarms", NotificationManager.IMPORTANCE_HIGH)
                .apply {
                    description = "Active alarm controls and full-screen alarm display"
                    setSound(null, null) // MediaPlayer owns looping alarm audio.
                    enableVibration(false)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    setBypassDnd(false) // Never silently change the user's DND policy.
                })
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "smartshuffle:ringing").apply {
                setReferenceCounted(false)
                acquire(10 * 60_000L)
            }
        AlarmReceiver.releaseHandoff()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val entry = AlarmEngine.active(this)
        if (entry == null) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }
        val notification = notification(entry)
        if (Build.VERSION.SDK_INT >= 29) startForeground(NOTIFICATION_ID, notification,
            ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        else startForeground(NOTIFICATION_ID, notification)
        if (currentId != entry.getString("id")) {
            stopAudio()
            val selected = AlarmEngine.playbackEntry(this) ?: return START_NOT_STICKY
            currentId = selected.getString("id")
            playingEntry = selected
            startAudio(selected)
        }
        handler.removeCallbacks(renewWakeLock)
        handler.postDelayed(renewWakeLock, 5 * 60_000L)
        return START_STICKY
    }

    private val renewWakeLock = object : Runnable {
        override fun run() {
            if (AlarmEngine.active(this@AlarmPlaybackService) == null) {
                stopSelf()
                return
            }
            wakeLock?.acquire(10 * 60_000L)
            handler.postDelayed(this, 5 * 60_000L)
        }
    }

    private fun notification(entry: JSONObject): Notification {
        val alarmId = entry.getString("alarmId")
        val options = if (Build.VERSION.SDK_INT >= 35) ActivityOptions.makeBasic().apply {
            // Only the explicit alarm screen PendingIntent receives BAL delegation.
            setPendingIntentCreatorBackgroundActivityStartMode(ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED)
        }.toBundle() else null
        val fullScreen = PendingIntent.getActivity(this, 0,
            Intent(this, ActiveAlarmActivity::class.java).setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE, options)
        fun action(action: String): PendingIntent = PendingIntent.getBroadcast(this, 0,
            Intent(this, AlarmReceiver::class.java).setAction(action)
                .setData(Uri.Builder().scheme("smartshuffle").authority("action")
                    .appendPath(action).appendPath(alarmId).build()).putExtra("alarmId", alarmId),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = Notification.Builder(this, AlarmEngine.NOTIFICATION_CHANNEL)
            .setSmallIcon(R.drawable.ic_alarm_notification)
            .setContentTitle(entry.optString("label").ifBlank { "Alarm" })
            .setContentText("Alarm ringing • tap to dismiss or snooze")
            .setCategory(Notification.CATEGORY_ALARM).setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true).setAutoCancel(false).setOnlyAlertOnce(true)
            .setContentIntent(fullScreen).setFullScreenIntent(fullScreen, true)
        if (entry.nullableInt("snoozeMinutes") != null) builder.addAction(
            Notification.Action.Builder(null, "Snooze", action(AlarmEngine.ACTION_SNOOZE)).build())
        builder.addAction(Notification.Action.Builder(null, "Dismiss", action(AlarmEngine.ACTION_DISMISS)).build())
        return builder.build()
    }

    private fun startAudio(entry: JSONObject) {
        val audio = getSystemService(AudioManager::class.java)
        focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE)
            .setAudioAttributes(audioAttributes).setAcceptsDelayedFocusGain(false)
            .setOnAudioFocusChangeListener { change ->
                // A competing alarm/call may temporarily own focus; do not dismiss persisted state.
                if (change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT || change == AudioManager.AUDIOFOCUS_LOSS) {
                    player?.let { runCatching { if (it.isPlaying) it.pause() } }
                } else if (change == AudioManager.AUDIOFOCUS_GAIN) {
                    player?.let { runCatching { it.start() } }
                }
            }.build()
        audio.requestAudioFocus(focus!!)
        if (entry.optBoolean("vibration", true)) {
            @Suppress("DEPRECATION")
            val device = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            vibrator = device
            device.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 650, 400, 650, 1000), 0))
        }
        val unlocked = getSystemService(UserManager::class.java).isUserUnlocked
        candidates = NativeRingAudioPolicy.availableCandidates(
            AlarmEngine.soundCandidates(this, entry), unlocked, packageName) +
            listOf("native-fallback://self-made") +
            // The default ringtone may resolve through an OEM/provider backed by CE storage.
            (if (unlocked) listOf(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM).toString())
            else emptyList())
        candidateIndex = 0
        tryNext(generation)
    }

    private fun tryNext(token: Int) {
        if (generation != token) return
        player?.release()
        player = null
        if (candidateIndex >= candidates.size) {
            // Keep the notification/vibration and retry the generated local tone.
            Log.e("SmartShuffleAlarm", "All audio candidates failed; retrying native tone")
            candidateIndex = candidates.indexOf("native-fallback://self-made").coerceAtLeast(0)
            handler.postDelayed({ tryNext(token) }, 3000L)
            return
        }
        val index = candidateIndex++
        val uri = candidates[index]
        val candidate = MediaPlayer()
        player = candidate
        try {
            candidate.setAudioAttributes(audioAttributes)
            candidate.setWakeMode(this, PowerManager.PARTIAL_WAKE_LOCK)
            candidate.isLooping = true
            when {
                uri == "native-fallback://self-made" -> candidate.setDataSource(fallbackTone().absolutePath)
                uri.startsWith("asset://") || uri.startsWith("flutter-asset://") || uri.startsWith("assets/") -> {
                    val assetPath = Uri.decode(uri.removePrefix("flutter-asset://").removePrefix("asset://")
                        .trimStart('/').removePrefix("flutter_assets/"))
                    // Copy because compressed Flutter assets do not expose an AssetFileDescriptor.
                    // APK assets are available during Direct Boot; keep their transient decode
                    // copy in the same DP cache as the generated fallback.
                    val target = File(deviceProtectedContext.cacheDir, "alarm-asset-${assetPath.hashCode()}.audio")
                    val input = runCatching { assets.open("flutter_assets/$assetPath") }
                        .getOrElse { assets.open("flutter_assets/assets/$assetPath") }
                    input.use {
                        FileOutputStream(target).use { output -> it.copyTo(output) }
                    }
                    candidate.setDataSource(target.absolutePath)
                }
                uri.startsWith("/") -> candidate.setDataSource(uri)
                uri.startsWith("file:") || uri.startsWith("content:") || uri.startsWith("android.resource:") ->
                    candidate.setDataSource(this, Uri.parse(uri))
                else -> error("Ring-time URI must be local")
            }
            candidate.setOnPreparedListener {
                if (generation != token || player !== candidate) return@setOnPreparedListener
                handler.removeCallbacksAndMessages(PREPARE_TIMEOUT)
                try {
                    candidate.start()
                } catch (_: Exception) {
                    handler.post { tryNext(token) }
                    return@setOnPreparedListener
                }
                // A failed history write must not interrupt already-playing alarm audio.
                runCatching {
                    AlarmEngine.playbackStarted(this, currentId ?: return@runCatching, uri,
                        uri != playingEntry?.array("soundUris")?.strings()?.firstOrNull() ||
                            uri == "native-fallback://self-made")
                }.onFailure { Log.e("SmartShuffleAlarm", "Could not persist playback event", it) }
            }
            candidate.setOnErrorListener { _, _, _ ->
                handler.removeCallbacksAndMessages(PREPARE_TIMEOUT)
                handler.post { if (player === candidate) tryNext(token) }
                true
            }
            candidate.prepareAsync()
            handler.postAtTime({ if (player === candidate && generation == token) tryNext(token) },
                PREPARE_TIMEOUT, android.os.SystemClock.uptimeMillis() + 5000L)
        } catch (_: Exception) {
            handler.post { tryNext(token) }
        }
    }

    /** Self-authored PCM WAV synthesized deterministically; never depends on OEM ringtone storage. */
    private fun fallbackTone(): File {
        // The generated fallback must remain playable before the first unlock. Imported audio
        // stays in credential-protected storage and is allowed to fail over to this file.
        val tone = File(deviceProtectedContext.cacheDir, "self_made_native_alarm_v1.wav")
        if (tone.exists() && tone.length() == 44L + 16_000 * 2 * 2) return tone
        val sampleRate = 16_000
        val samples = sampleRate * 2
        val bytes = ByteBuffer.allocate(44 + samples * 2).order(ByteOrder.LITTLE_ENDIAN)
        bytes.put("RIFF".toByteArray()).putInt(36 + samples * 2).put("WAVEfmt ".toByteArray())
            .putInt(16).putShort(1.toShort()).putShort(1.toShort()).putInt(sampleRate)
            .putInt(sampleRate * 2).putShort(2.toShort()).putShort(16.toShort())
            .put("data".toByteArray()).putInt(samples * 2)
        for (sample in 0 until samples) {
            val t = sample.toDouble() / sampleRate
            val phase = sample % (sampleRate / 2)
            val envelope = if (phase < sampleRate * 0.35)
                minOf(1.0, phase / 160.0, (sampleRate * 0.35 - phase) / 160.0).coerceAtLeast(0.0) else 0.0
            val frequency = if (sample < sampleRate) 660.0 else 880.0
            bytes.putShort((sin(2 * PI * frequency * t) * envelope * 20_000).toInt().toShort())
        }
        android.util.AtomicFile(tone).let { atomic ->
            val output = atomic.startWrite()
            try {
                output.write(bytes.array())
                atomic.finishWrite(output)
            } catch (error: Exception) {
                atomic.failWrite(output)
                throw error
            }
        }
        return tone
    }

    private fun stopAudio() {
        generation++
        handler.removeCallbacksAndMessages(PREPARE_TIMEOUT)
        player?.release()
        player = null
        vibrator?.cancel()
        vibrator = null
        focus?.let { getSystemService(AudioManager::class.java).abandonAudioFocusRequest(it) }
        focus = null
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Swiping away the Flutter task does not stop this service or cancel OS alarms.
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        stopAudio()
        stopForeground(STOP_FOREGROUND_REMOVE)
        wakeLock?.let { if (it.isHeld) it.release() }
        super.onDestroy()
    }

    companion object {
        private const val NOTIFICATION_ID = 8701
        private val PREPARE_TIMEOUT = Any()
    }
}
