package org.smartshuffle.smart_shuffle_alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.text.format.DateFormat
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.util.Date
import java.util.Locale

/** Native launcher widget; neither a Flutter engine nor a custom clock timer is needed. */
class AlarmWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = refresh(context)

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle
    ) = refresh(context)

    override fun onDisabled(context: Context) = releaseConfigurationObserver(context)

    override fun onReceive(context: Context, intent: Intent) {
        try {
            super.onReceive(context, intent)
            if (intent.action in refreshActions) refresh(context)
        } catch (error: Exception) {
            Log.w(TAG, "Widget event failed", error)
        }
    }

    companion object {
        private const val TAG = "SmartShuffleWidget"
        private var configurationReceiver: BroadcastReceiver? = null
        private val refreshActions = setOf(
            Intent.ACTION_LOCKED_BOOT_COMPLETED, Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_DATE_CHANGED, Intent.ACTION_LOCALE_CHANGED, Intent.ACTION_CONFIGURATION_CHANGED,
            Intent.ACTION_USER_UNLOCKED, AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED
        )

        internal fun bootCount(context: Context): Int = try {
            Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, -1)
        } catch (_: Exception) {
            -1 // A diagnostic must never prevent an alarm from being armed.
        }

        /** Called only after persistence. All widget failures stay outside the alarm failure path. */
        internal fun refresh(context: Context, snapshot: JSONObject? = null) {
            try {
                val manager = AppWidgetManager.getInstance(context)
                val ids = manager.getAppWidgetIds(ComponentName(context, AlarmWidgetProvider::class.java))
                if (ids.isEmpty()) return
                observeConfiguration(context)
                val state = snapshot ?: AlarmEngine.widgetSnapshot(context)
                val exact = Build.VERSION.SDK_INT < 31 ||
                    context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()
                val model = NativeWidgetProjection.project(state, System.currentTimeMillis(), exact, bootCount(context))
                for (id in ids) {
                    try {
                        manager.updateAppWidget(id, views(context, model, manager.getAppWidgetOptions(id)))
                    } catch (error: Exception) {
                        Log.w(TAG, "Widget update failed", error)
                    }
                }
            } catch (error: Exception) {
                Log.w(TAG, "Widget snapshot unavailable", error)
                // Replace a stale 'next alarm' if storage cannot be read; never erase the plan.
                showUnavailable(context)
            }
        }

        @Synchronized
        private fun observeConfiguration(context: Context) {
            if (configurationReceiver != null) return
            // CONFIGURATION_CHANGED is registered-only; the manifest alone cannot receive it.
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context, intent: Intent) = refresh(context)
            }
            try {
                val app = context.applicationContext
                val filter = IntentFilter(Intent.ACTION_CONFIGURATION_CHANGED)
                if (Build.VERSION.SDK_INT >= 33) {
                    app.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
                } else {
                    @Suppress("UnspecifiedRegisterReceiverFlag")
                    app.registerReceiver(receiver, filter)
                }
                configurationReceiver = receiver
            } catch (error: Exception) {
                Log.w(TAG, "Widget configuration observer unavailable", error)
            }
        }

        @Synchronized
        private fun releaseConfigurationObserver(context: Context) {
            val receiver = configurationReceiver ?: return
            try {
                context.applicationContext.unregisterReceiver(receiver)
            } catch (error: Exception) {
                Log.w(TAG, "Widget configuration observer cleanup failed", error)
            } finally {
                configurationReceiver = null
            }
        }

        private fun showUnavailable(context: Context) {
            try {
                val manager = AppWidgetManager.getInstance(context)
                val ids = manager.getAppWidgetIds(ComponentName(context, AlarmWidgetProvider::class.java))
                for (id in ids) {
                    val view = views(context, NativeWidgetProjection.Model(NativeWidgetProjection.Kind.NONE),
                        manager.getAppWidgetOptions(id))
                    view.setTextViewText(R.id.widget_status, context.getString(R.string.widget_unavailable))
                    view.setTextViewText(R.id.widget_detail, context.getString(R.string.widget_open_to_check))
                    manager.updateAppWidget(id, view)
                }
            } catch (error: Exception) {
                Log.w(TAG, "Widget fallback failed", error)
            }
        }

        internal fun views(context: Context, model: NativeWidgetProjection.Model, options: Bundle): RemoteViews {
            val view = RemoteViews(context.packageName, R.layout.alarm_widget)
            // TextClock chooses the user's 12/24-hour preference and updates itself in the host.
            val locale = context.resources.configuration.locales[0] ?: Locale.getDefault()
            view.setCharSequence(R.id.widget_clock, "setFormat12Hour", DateFormat.getBestDateTimePattern(locale, "hm"))
            view.setCharSequence(R.id.widget_clock, "setFormat24Hour", DateFormat.getBestDateTimePattern(locale, "Hm"))
            view.setCharSequence(R.id.widget_date, "setFormat12Hour", DateFormat.getBestDateTimePattern(locale, "EEE d MMM"))
            view.setCharSequence(R.id.widget_date, "setFormat24Hour", DateFormat.getBestDateTimePattern(locale, "EEE d MMM"))
            val compact = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 160) < 140
            view.setViewVisibility(R.id.widget_date, if (compact) View.GONE else View.VISIBLE)
            view.setTextViewTextSize(R.id.widget_clock, android.util.TypedValue.COMPLEX_UNIT_SP, if (compact) 28f else 42f)
            view.setInt(R.id.widget_detail, "setMaxLines", if (compact) 1 else 2)
            val padding = ((if (compact) 12 else 16) * context.resources.displayMetrics.density).toInt()
            view.setViewPadding(R.id.widget_root, padding, padding, padding, padding)
            val status = context.getString(when (model.kind) {
                NativeWidgetProjection.Kind.NONE -> R.string.widget_no_alarm
                NativeWidgetProjection.Kind.NEXT -> R.string.widget_next_alarm
                NativeWidgetProjection.Kind.SNOOZED -> R.string.widget_snoozed
                NativeWidgetProjection.Kind.RINGING -> R.string.widget_ringing
                NativeWidgetProjection.Kind.NOT_SCHEDULED -> R.string.widget_not_scheduled
            })
            val time = model.fireAtMs?.let {
                val skeleton = if (DateFormat.is24HourFormat(context)) "EEE d MMM Hm" else "EEE d MMM hm"
                DateFormat.format(DateFormat.getBestDateTimePattern(locale, skeleton), Date(it)).toString()
            }
            val detail = when (model.kind) {
                NativeWidgetProjection.Kind.NONE -> context.getString(R.string.widget_open_to_add)
                NativeWidgetProjection.Kind.RINGING -> model.label.ifBlank { context.getString(R.string.widget_open_app) }
                NativeWidgetProjection.Kind.NOT_SCHEDULED -> context.getString(R.string.widget_open_to_check)
                else -> listOfNotNull(time, model.label.takeIf { it.isNotBlank() }).joinToString(" · ")
            }
            view.setTextViewText(R.id.widget_status, status)
            view.setTextViewText(R.id.widget_detail, detail)
            val open = PendingIntent.getActivity(context, 0,
                Intent(context, MainActivity::class.java).setAction("org.smartshuffle.widget.OPEN")
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            view.setOnClickPendingIntent(R.id.widget_root, open)
            // Keep TextClock's live accessibility text; do not freeze a time in the root description.
            return view
        }
    }
}
