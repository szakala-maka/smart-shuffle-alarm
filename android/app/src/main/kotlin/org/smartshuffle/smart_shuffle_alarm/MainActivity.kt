package org.smartshuffle.smart_shuffle_alarm

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var permissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AlarmEngine.CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "schedule" -> {
                            val status = AlarmEngine.schedule(this,
                                call.arguments as? Map<*, *> ?: error("schedule requires a map"))
                            if (status["scheduleConflict"] != true && AlarmEngine.active(this) != null) AlarmReceiver.startPlayback(this)
                            result.success(status)
                        }
                        "status" -> result.success(AlarmEngine.status(this))
                        "events" -> result.success(AlarmEngine.events(this))
                        "ackEvents" -> {
                            val ids = call.argument<List<String>>("ids") ?: error("ids required")
                            AlarmEngine.ackEvents(this, ids.toSet())
                            result.success(null)
                        }
                        "snooze", "dismiss" -> {
                            val alarmId = call.argument<String>("alarmId") ?: error("alarmId required")
                            val changed = AlarmEngine.action(this, alarmId, call.method == "snooze")
                            if (changed) AlarmReceiver.refreshPlayback(this)
                            result.success(changed)
                        }
                        "manual" -> {
                            val alarmId = call.argument<String>("alarmId") ?: error("alarmId required")
                            result.success(AlarmEngine.manual(this, alarmId))
                        }
                        "requestPermissions" -> {
                            if (permissionResult != null) result.error("permission_request_in_progress", null, null)
                            else if (Build.VERSION.SDK_INT >= 33 &&
                                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                                permissionResult = result
                                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_REQUEST)
                            } else result.success(AlarmEngine.status(this))
                        }
                        "openBatterySettings" -> openSettings(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS), result)
                        "openExactAlarmSettings" -> {
                            if (Build.VERSION.SDK_INT in 31..32) openSettings(
                                Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")), result)
                            else result.success(true)
                        }
                        "openNotificationSettings" -> openSettings(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName), result)
                        "openFullScreenSettings" -> {
                            if (Build.VERSION.SDK_INT >= 34) openSettings(
                                Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$packageName")), result)
                            else result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: IllegalArgumentException) {
                    result.error("invalid_arguments", error.message, null)
                } catch (error: Exception) {
                    result.error("native_alarm_failure", error.message, null)
                }
            }
    }

    private fun openSettings(intent: Intent, result: MethodChannel.Result) {
        try {
            startActivity(intent)
            result.success(true)
        } catch (_: ActivityNotFoundException) {
            result.success(false)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == NOTIFICATION_REQUEST) {
            permissionResult?.success(AlarmEngine.status(this))
            permissionResult = null
        }
    }

    override fun onResume() {
        super.onResume()
        try {
            if (AlarmEngine.reconcile(this, "app_resume")) AlarmReceiver.startPlayback(this)
        } catch (error: Exception) {
            Log.e("SmartShuffleAlarm", "Native startup reconciliation failed", error)
        }
    }

    override fun onDestroy() {
        permissionResult?.error("activity_destroyed", "Retry permission request after activity recreation", null)
        permissionResult = null
        super.onDestroy()
    }

    companion object { private const val NOTIFICATION_REQUEST = 7401 }
}
