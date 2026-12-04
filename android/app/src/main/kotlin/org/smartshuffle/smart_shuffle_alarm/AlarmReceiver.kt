package org.smartshuffle.smart_shuffle_alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.util.Log

/** Explicit alarm/action delivery and system reconciliation; no Dart isolate is needed. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            when (intent.action) {
                AlarmEngine.ACTION_FIRE -> {
                    val active = AlarmEngine.fire(context, intent.getStringExtra("alarmId") ?: "",
                        intent.getStringExtra("occurrenceId") ?: "")
                    if (active) startPlayback(context)
                }
                AlarmEngine.ACTION_SNOOZE, AlarmEngine.ACTION_DISMISS -> {
                    val changed = AlarmEngine.action(context, intent.getStringExtra("alarmId") ?: "",
                        intent.action == AlarmEngine.ACTION_SNOOZE)
                    if (changed) refreshPlayback(context)
                }
                else -> {
                    val active = AlarmEngine.reconcile(context, intent.action ?: "system")
                    if (active) {
                        // Keep both locked/unlocked boot reconciliation away from a direct FGS
                        // launch: Android 15+ restricts BOOT_COMPLETED mediaPlayback starts.
                        // Restore through a real exact alarm callback, which is an FGS start exemption.
                        val operation = PendingIntent.getBroadcast(context, 1,
                            Intent(context, AlarmReceiver::class.java).setAction(AlarmEngine.ACTION_FIRE)
                                .setData(Uri.parse("smartshuffle://restore-active")),
                            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                        context.getSystemService(AlarmManager::class.java).setAlarmClock(
                            AlarmManager.AlarmClockInfo(System.currentTimeMillis() + 1500,
                                PendingIntent.getActivity(context, 1, Intent(context, ActiveAlarmActivity::class.java),
                                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)), operation)
                    }
                }
            }
        } catch (error: Exception) {
            // A corrupt store/denied grant is never represented as successfully scheduled.
            Log.e("SmartShuffleAlarm", "Native alarm delivery/reconciliation failed", error)
        }
    }

    companion object {
        private var handoff: PowerManager.WakeLock? = null

        @Synchronized
        fun startPlayback(context: Context) {
            releaseHandoff()
            handoff = context.getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "smartshuffle:receiver")
                .apply { acquire(30_000L) }
            try {
                context.startForegroundService(Intent(context, AlarmPlaybackService::class.java)
                    .setAction(AlarmEngine.ACTION_REFRESH))
            } catch (error: RuntimeException) {
                releaseHandoff()
                Log.e("SmartShuffleAlarm", "OS rejected alarm foreground service", error)
            }
        }

        @Synchronized
        fun releaseHandoff() {
            handoff?.let { if (it.isHeld) it.release() }
            handoff = null
        }

        fun refreshPlayback(context: Context) {
            // Notification actions reach the already-running service; do not start an empty FGS.
            if (AlarmEngine.active(context) != null) startPlayback(context)
            else context.stopService(Intent(context, AlarmPlaybackService::class.java))
        }
    }
}
