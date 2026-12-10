package org.smartshuffle.smart_shuffle_alarm

import android.app.AlarmManager
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.os.LocaleList
import android.view.View
import android.widget.FrameLayout
import android.widget.TextClock
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale

/** DUMP-protected debug fixture only: inflate and apply real RemoteViews on Android. */
internal object DebugWidgetChecks {
    fun run(context: Context): JSONObject {
        val registered = AppWidgetManager.getInstance(context).installedProviders
            .filter { it.provider.packageName == context.packageName }
            .map { it.provider.className }.toSet()
        val expected = AlarmWidgetProvider.providers.keys.map { it.name }.toSet()
        check(registered.containsAll(expected)) { "Missing widget provider: ${expected - registered}" }
        val state = AlarmEngine.widgetSnapshot(context)
        val exact = Build.VERSION.SDK_INT < 31 ||
            context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()
        val model = NativeWidgetProjection.project(state, System.currentTimeMillis(), exact,
            AlarmWidgetProvider.bootCount(context))
        val cases = JSONArray()
        for ((provider, variant) in AlarmWidgetProvider.providers) {
            val heights = if (variant == AlarmWidgetProvider.Companion.Variant.CLOCK) listOf(72, 160) else listOf(120, 180)
            for (night in listOf(false, true)) {
                for (height in heights) {
                    for (locale in listOf(Locale.US, Locale.forLanguageTag("pl-PL"))) {
                        val configuration = Configuration(context.resources.configuration).apply {
                            uiMode = (uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or
                                if (night) Configuration.UI_MODE_NIGHT_YES else Configuration.UI_MODE_NIGHT_NO
                            setLocales(LocaleList(locale))
                            fontScale = 1.5f
                        }
                        val themed = context.createConfigurationContext(configuration)
                        val options = Bundle().apply {
                            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 180)
                            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, height)
                        }
                        val remote = AlarmWidgetProvider.views(themed, model, options, variant)
                        // This executes every remote action, including TextClock formats,
                        // visibility, sizing and click PendingIntent wiring.
                        val root = remote.apply(themed, FrameLayout(themed))
                        val clock = root.findViewById<TextClock>(R.id.widget_clock)
                        val date = root.findViewById<TextClock>(R.id.widget_date)
                        if (variant == AlarmWidgetProvider.Companion.Variant.NEXT_ALARM) {
                            check(clock == null && date == null) { "Next-alarm widget must not show a live clock" }
                            check(root.findViewById<TextView>(R.id.widget_alarm_time).text.isNotBlank())
                        } else {
                            check(!clock.format12Hour.isNullOrBlank() && !clock.format24Hour.isNullOrBlank())
                            check(date.visibility == if (height < variant.compactBelow) View.GONE else View.VISIBLE)
                        }
                        if (variant == AlarmWidgetProvider.Companion.Variant.CLOCK) {
                            check(root.findViewById<TextView>(R.id.widget_status) == null)
                            check(root.findViewById<TextView>(R.id.widget_detail) == null)
                        } else {
                            check(root.findViewById<TextView>(R.id.widget_status).text.isNotBlank())
                            check(root.findViewById<TextView>(R.id.widget_detail).text.isNotBlank())
                        }
                        val widthPx = (180 * themed.resources.displayMetrics.density).toInt()
                        val heightPx = (height * themed.resources.displayMetrics.density).toInt()
                        root.measure(View.MeasureSpec.makeMeasureSpec(widthPx, View.MeasureSpec.EXACTLY),
                            View.MeasureSpec.makeMeasureSpec(heightPx, View.MeasureSpec.EXACTLY))
                        root.layout(0, 0, widthPx, heightPx)
                        val timeView = clock ?: root.findViewById<TextView>(R.id.widget_alarm_time)
                        check(timeView.width > 0 && timeView.height > 0)
                        cases.put(JSONObject().put("variant", variant.name).put("provider", provider.name).put("night", night).put("heightDp", height)
                            .put("locale", locale.toLanguageTag()).put("fontScale", 1.5))
                    }
                }
            }
        }
        // Unconfirmed entries must never acquire the large confirmed-time treatment.
        val alarmStates = JSONArray()
        for (kind in NativeWidgetProjection.Kind.entries) {
            val sample = NativeWidgetProjection.Model(kind, "qa", "Morning", System.currentTimeMillis() + 3_600_000)
            val root = AlarmWidgetProvider.views(context, sample, Bundle(),
                AlarmWidgetProvider.Companion.Variant.NEXT_ALARM).apply(context, FrameLayout(context))
            val time = root.findViewById<TextView>(R.id.widget_alarm_time).text.toString()
            val confirmed = kind in setOf(NativeWidgetProjection.Kind.NEXT,
                NativeWidgetProjection.Kind.SNOOZED, NativeWidgetProjection.Kind.RINGING)
            check((time != context.getString(R.string.widget_no_time)) == confirmed)
            alarmStates.put(kind.name)
        }
        return JSONObject().put("providerFound", true).put("providers", JSONArray(expected.toList()))
            .put("rendered", cases).put("alarmStates", alarmStates).put("model", model.kind.name)
    }
}
