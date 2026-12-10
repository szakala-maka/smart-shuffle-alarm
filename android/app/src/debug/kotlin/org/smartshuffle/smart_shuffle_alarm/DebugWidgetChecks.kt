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
        val providerFound = AppWidgetManager.getInstance(context).installedProviders.any {
            it.provider.packageName == context.packageName &&
                it.provider.className == AlarmWidgetProvider::class.java.name
        }
        check(providerFound) { "Widget not registered with AppWidgetManager" }
        val state = AlarmEngine.widgetSnapshot(context)
        val exact = Build.VERSION.SDK_INT < 31 ||
            context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()
        val model = NativeWidgetProjection.project(state, System.currentTimeMillis(), exact,
            AlarmWidgetProvider.bootCount(context))
        val cases = JSONArray()
        for (night in listOf(false, true)) {
            for (height in listOf(120, 180)) {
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
                    val remote = AlarmWidgetProvider.views(themed, model, options)
                    // This executes every remote action, including TextClock formats,
                    // visibility, sizing and click PendingIntent wiring.
                    val root = remote.apply(themed, FrameLayout(themed))
                    val clock = root.findViewById<TextClock>(R.id.widget_clock)
                    val date = root.findViewById<TextClock>(R.id.widget_date)
                    check(!clock.format12Hour.isNullOrBlank() && !clock.format24Hour.isNullOrBlank())
                    check(date.visibility == if (height < 140) View.GONE else View.VISIBLE)
                    check(root.findViewById<TextView>(R.id.widget_status).text.isNotBlank())
                    check(root.findViewById<TextView>(R.id.widget_detail).text.isNotBlank())
                    val widthPx = (180 * themed.resources.displayMetrics.density).toInt()
                    val heightPx = (height * themed.resources.displayMetrics.density).toInt()
                    root.measure(View.MeasureSpec.makeMeasureSpec(widthPx, View.MeasureSpec.EXACTLY),
                        View.MeasureSpec.makeMeasureSpec(heightPx, View.MeasureSpec.EXACTLY))
                    root.layout(0, 0, widthPx, heightPx)
                    check(clock.width > 0 && clock.height > 0)
                    cases.put(JSONObject().put("night", night).put("heightDp", height)
                        .put("locale", locale.toLanguageTag()).put("fontScale", 1.5))
                }
            }
        }
        return JSONObject().put("providerFound", providerFound).put("rendered", cases)
            .put("model", model.kind.name)
    }
}
