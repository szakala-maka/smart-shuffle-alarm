package org.smartshuffle.smart_shuffle_alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import org.json.JSONObject

/** Debug-only, DUMP-protected host acceptance seam through real production APIs. */
class DebugAlarmFixtureReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            require(intent.action == "org.smartshuffle.smart_shuffle_alarm.QA")
            if (intent.getStringExtra("command") == "widget") {
                resultData = DebugWidgetChecks.run(context).toString()
                resultCode = 1
                return
            }
            var scheduleStatus: Map<String, Any?>? = null
            when (intent.getStringExtra("command")) {
                "schedule" -> {
                    val payload = JSONObject(intent.getStringExtra("payload") ?: error("payload required"))
                    scheduleStatus = AlarmEngine.schedule(context, codecValue(payload) as Map<*, *>)
                    if (scheduleStatus["scheduleConflict"] != true && AlarmEngine.active(context) != null) {
                        AlarmReceiver.startPlayback(context)
                    }
                }
                "snooze", "dismiss" -> {
                    AlarmEngine.action(context, intent.getStringExtra("alarmId") ?: error("alarmId required"),
                        intent.getStringExtra("command") == "snooze")
                    AlarmReceiver.refreshPlayback(context)
                }
                "manual" -> AlarmEngine.manual(context, intent.getStringExtra("alarmId") ?: error("alarmId required"))
                "reconcile" -> AlarmEngine.reconcile(context, "debug-fixture")
                "status" -> Unit
                else -> error("Unknown command")
            }
            resultCode = 1
            resultData = JSONObject(scheduleStatus ?: AlarmEngine.status(context)).toString()
        } catch (error: Exception) {
            resultCode = 0
            resultData = "${error.javaClass.simpleName}: ${error.message}"
        }
    }
}
