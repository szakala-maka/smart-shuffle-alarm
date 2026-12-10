package org.smartshuffle.smart_shuffle_alarm

import android.app.Activity
import android.app.KeyguardManager
import android.content.Intent
import android.content.res.ColorStateList
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.UserManager
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import java.text.DateFormat
import java.util.Date

/** Immediate native controls on the lock screen; cold Flutter startup cannot delay a ring. */
class ActiveAlarmActivity : Activity() {
    private val handler = Handler(Looper.getMainLooper())
    private var displayedId: String? = null
    private var alarmId: String? = null
    private lateinit var label: TextView
    private lateinit var clock: TextView
    private lateinit var snooze: Button
    private lateinit var open: Button
    private val refresh = object : Runnable {
        override fun run() {
            update()
            handler.postDelayed(this, 500L)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        getSystemService(KeyguardManager::class.java).requestDismissKeyguard(this, null)
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(40, 48, 40, 48)
            setBackgroundColor(getColor(R.color.widget_surface))
        }
        clock = TextView(this).apply { textSize = 56f; setTextColor(getColor(R.color.widget_primary)) }
        label = TextView(this).apply { textSize = 26f; setTextColor(getColor(R.color.widget_primary)); gravity = Gravity.CENTER }
        snooze = Button(this).apply {
            setOnClickListener { performAction(true) }
        }
        val dismiss = Button(this).apply {
            text = "Dismiss"
            setOnClickListener { performAction(false) }
        }
        open = Button(this).apply {
            text = "Open Smart Shuffle Alarm"
            setOnClickListener {
                if (getSystemService(UserManager::class.java).isUserUnlocked) {
                    startActivity(Intent(this@ActiveAlarmActivity, MainActivity::class.java))
                }
            }
        }
        for (view in listOf(clock, label, snooze, dismiss, open)) {
            layout.addView(view, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT).apply { topMargin = 20 })
        }
        for (button in listOf(snooze, dismiss, open)) {
            button.backgroundTintList = ColorStateList.valueOf(getColor(R.color.widget_accent))
            button.setTextColor(getColor(R.color.widget_surface))
        }
        setContentView(layout)
        update()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        update()
    }

    override fun onResume() {
        super.onResume()
        handler.post(refresh)
    }

    override fun onPause() {
        handler.removeCallbacks(refresh)
        super.onPause()
    }

    private fun update() {
        val entry = AlarmEngine.active(this)
        if (entry == null) {
            finish()
            return
        }
        clock.text = DateFormat.getTimeInstance(DateFormat.SHORT).format(Date())
        val unlocked = getSystemService(UserManager::class.java).isUserUnlocked
        open.isEnabled = unlocked
        open.text = if (unlocked) "Open Smart Shuffle Alarm" else "Unlock to open Smart Shuffle Alarm"
        if (displayedId != entry.getString("id")) {
            displayedId = entry.getString("id")
            alarmId = entry.getString("alarmId")
            label.text = entry.optString("label").ifBlank { "Alarm" }
            val minutes = entry.nullableInt("snoozeMinutes")
            snooze.visibility = if (minutes == null) View.GONE else View.VISIBLE
            snooze.text = "Snooze $minutes minutes"
        }
    }

    private fun performAction(snooze: Boolean) {
        alarmId?.let {
            if (AlarmEngine.action(this, it, snooze)) AlarmReceiver.refreshPlayback(this)
        }
        update()
    }
}
