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
open class AlarmWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = refresh(context)

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle
    ) = refresh(context)

    override fun onDisabled(context: Context) {
        // Android invokes this per provider type. Other variants may still be installed.
        try {
            if (installed(context, AppWidgetManager.getInstance(context)).isEmpty()) {
                releaseConfigurationObserver(context)
            }
        } catch (error: Exception) {
            Log.w(TAG, "Widget removal check failed", error)
        }
    }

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
        internal enum class Variant(val layout: Int, val compactBelow: Int) {
            CLOCK_AND_ALARM(R.layout.alarm_widget, 140),
            CLOCK(R.layout.clock_widget, 120),
            NEXT_ALARM(R.layout.next_alarm_widget, 140)
        }

        internal val providers = linkedMapOf(
            AlarmWidgetProvider::class.java to Variant.CLOCK_AND_ALARM,
            ClockWidgetProvider::class.java to Variant.CLOCK,
            NextAlarmWidgetProvider::class.java to Variant.NEXT_ALARM
        )

        private fun installed(context: Context, manager: AppWidgetManager): List<Pair<Int, Variant>> =
            providers.flatMap { (provider, variant) ->
                manager.getAppWidgetIds(ComponentName(context, provider)).map { it to variant }
            }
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
                val widgets = installed(context, manager)
                if (widgets.isEmpty()) return
                observeConfiguration(context)
                // A standalone clock has no dependency on alarm storage or permissions.
                val model = if (widgets.any { it.second != Variant.CLOCK }) {
                    val state = snapshot ?: AlarmEngine.widgetSnapshot(context)
                    val exact = Build.VERSION.SDK_INT < 31 ||
                        context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()
                    NativeWidgetProjection.project(state, System.currentTimeMillis(), exact, bootCount(context))
                } else NativeWidgetProjection.Model(NativeWidgetProjection.Kind.NONE)
                for ((id, variant) in widgets) {
                    try {
                        manager.updateAppWidget(id, views(context, model, manager.getAppWidgetOptions(id), variant))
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
                for ((id, variant) in installed(context, manager)) {
                    val view = views(context, NativeWidgetProjection.Model(NativeWidgetProjection.Kind.NONE),
                        manager.getAppWidgetOptions(id), variant)
                    if (variant != Variant.CLOCK) {
                        view.setTextViewText(R.id.widget_status, context.getString(R.string.widget_unavailable))
                        view.setTextViewText(R.id.widget_detail, context.getString(R.string.widget_open_to_check))
                    }
                    manager.updateAppWidget(id, view)
                }
            } catch (error: Exception) {
                Log.w(TAG, "Widget fallback failed", error)
            }
        }

        internal fun views(
            context: Context, model: NativeWidgetProjection.Model, options: Bundle,
            variant: Variant = Variant.CLOCK_AND_ALARM
        ): RemoteViews {
            val view = RemoteViews(context.packageName, variant.layout)
            // TextClock chooses the user's 12/24-hour preference and updates itself in the host.
            val locale = context.resources.configuration.locales[0] ?: Locale.getDefault()
            val compact = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 160) < variant.compactBelow
            if (variant != Variant.NEXT_ALARM) {
                view.setCharSequence(R.id.widget_clock, "setFormat12Hour", DateFormat.getBestDateTimePattern(locale, "hm"))
                view.setCharSequence(R.id.widget_clock, "setFormat24Hour", DateFormat.getBestDateTimePattern(locale, "Hm"))
                view.setCharSequence(R.id.widget_date, "setFormat12Hour", DateFormat.getBestDateTimePattern(locale, "EEE d MMM"))
                view.setCharSequence(R.id.widget_date, "setFormat24Hour", DateFormat.getBestDateTimePattern(locale, "EEE d MMM"))
                view.setViewVisibility(R.id.widget_date, if (compact) View.GONE else View.VISIBLE)
                view.setTextViewTextSize(R.id.widget_clock, android.util.TypedValue.COMPLEX_UNIT_SP, if (compact) 28f else 42f)
            }
            if (variant != Variant.CLOCK) view.setInt(R.id.widget_detail, "setMaxLines", if (compact) 1 else 2)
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
            if (variant != Variant.CLOCK) {
                view.setTextViewText(R.id.widget_status, status)
                view.setTextViewText(R.id.widget_detail, detail)
            }
            if (variant == Variant.NEXT_ALARM) {
                // An unregistered plan is not displayed as a confirmed alarm time.
                val confirmed = model.kind in setOf(NativeWidgetProjection.Kind.NEXT,
                    NativeWidgetProjection.Kind.SNOOZED, NativeWidgetProjection.Kind.RINGING)
                val alarmTime = if (confirmed) model.fireAtMs?.let {
                    DateFormat.getTimeFormat(context).format(Date(it))
                } else null
                view.setTextViewText(R.id.widget_alarm_time, alarmTime ?: context.getString(R.string.widget_no_time))
                view.setTextViewTextSize(R.id.widget_alarm_time, android.util.TypedValue.COMPLEX_UNIT_SP,
                    if (compact) 28f else 42f)
                // The large time already identifies the occurrence; keep its detail concise.
                if (confirmed && model.fireAtMs != null) {
                    val day = DateFormat.format(DateFormat.getBestDateTimePattern(locale, "EEE d MMM"),
                        Date(model.fireAtMs)).toString()
                    view.setTextViewText(R.id.widget_detail,
                        listOfNotNull(day, model.label.takeIf { it.isNotBlank() }).joinToString(" · "))
                }
            }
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
