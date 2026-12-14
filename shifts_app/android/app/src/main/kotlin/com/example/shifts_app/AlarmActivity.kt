package com.example.shifts_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.MediaPlayer
import android.os.Build
import android.os.Bundle
import android.app.KeyguardManager
import android.graphics.BitmapFactory
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.LayerDrawable
import android.media.AudioAttributes
import android.media.AudioManager
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.Gravity
import android.view.WindowManager
import android.util.Log
import android.widget.FrameLayout
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextClock
import android.widget.TextView
import android.widget.Toast
import io.flutter.embedding.android.FlutterActivity
import java.util.Calendar

class AlarmActivity : FlutterActivity() {
    private var mediaPlayer: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var vibrator: Vibrator? = null
    private var alarmLabel = "Alarm"
    private var toneId = "mixkit_morning_clock_alarm_1003"
    private var alarmType = "wake"
    private var taskDate: String? = null

    private fun dp(value: Int): Int =
        (value * resources.displayMetrics.density).toInt()

    private fun actionButton(
        text: String,
        backgroundColor: Int,
        textColor: Int,
        strokeColor: Int? = null,
        onClick: () -> Unit,
    ): Button {
        val buttonBackground = GradientDrawable().apply {
            setColor(backgroundColor)
            cornerRadius = dp(16).toFloat()
            strokeColor?.let { setStroke(dp(2), it) }
        }
        return Button(this).apply {
            this.text = text
            isAllCaps = false
            setTextColor(textColor)
            this.background = buttonBackground
            elevation = 0f
            setOnClickListener { onClick() }
        }
    }

    private fun startVibration() {
        vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE)
                as VibratorManager
            manager.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        val pattern = longArrayOf(0, 700, 400, 700, 400)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator?.vibrate(
                VibrationEffect.createWaveform(pattern, 0),
                null,
            )
        } else {
            @Suppress("DEPRECATION")
            vibrator?.vibrate(pattern, 0)
        }
        Log.d("RemindMeAlarm", "VIBRATION loop started")
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = powerManager.newWakeLock(
            PowerManager.FULL_WAKE_LOCK or
                PowerManager.ACQUIRE_CAUSES_WAKEUP or
                PowerManager.ON_AFTER_RELEASE,
            "RemindMe:AlarmScreen",
        )
        wakeLock?.acquire(10 * 60 * 1000L)
        window.addFlags(
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
            val keyguardManager =
                getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
            keyguardManager.requestDismissKeyguard(this, null)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            )
        }
        alarmLabel = intent.getStringExtra("label") ?: "Alarm"
        toneId = intent.getStringExtra("toneId")
            ?: "mixkit_morning_clock_alarm_1003"
        alarmType = intent.getStringExtra("alarmType") ?: "wake"
        taskDate = intent.getStringExtra("taskDate")
        Log.d("RemindMeAlarm", "ACTIVITY opened label=$alarmLabel tone=$toneId")

        val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
        val isNight = hour >= 18 || hour < 6
        val isMorning = hour in 6..11
        val primaryTextColor = if (isNight) 0xFFF8FAFC.toInt() else 0xFF2B1E1A.toInt()
        val secondaryTextColor = if (isNight) 0xFF94A3B8.toInt() else 0xFF5C4740.toInt()
        val accentColor = when {
            isNight -> 0xFF38BDF8.toInt()
            isMorning -> 0xFFF26A4F.toInt()
            else -> 0xFFE97835.toInt()
        }
        val glassColor = if (isNight) 0x9E0F172A.toInt() else 0xAAFFFFFF.toInt()
        val rimColor = if (isNight) 0x387DD3FC.toInt() else 0x99F26A4F.toInt()
        if (isNight) {
            window.statusBarColor = 0xFF0F172A.toInt()
            window.navigationBarColor = 0xFF0F172A.toInt()
        }
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(24), dp(28), dp(24), dp(20))
            background = if (isNight) {
                val sky = BitmapDrawable(
                    resources,
                    BitmapFactory.decodeResource(resources, R.drawable.night_sky),
                ).apply { gravity = Gravity.FILL }
                LayerDrawable(
                    arrayOf<Drawable>(
                        sky,
                        ColorDrawable(0x660F172A.toInt()),
                    ),
                )
            } else {
                GradientDrawable(
                    GradientDrawable.Orientation.TL_BR,
                    if (isMorning) {
                        intArrayOf(
                            0xFFEAF6FF.toInt(),
                            0xFFE5F2FC.toInt(),
                            0xFFD6EAF8.toInt(),
                        )
                    } else {
                        intArrayOf(
                            0xFFFFF8E8.toInt(),
                            0xFFFFEFC8.toInt(),
                            0xFFFFE0A1.toInt(),
                        )
                    },
                )
            }
        }

        val badge = TextView(this).apply {
            text = if (isNight) "ALARM RINGING" else "RISE & SHINE"
            textSize = 14f
            letterSpacing = 0.08f
            gravity = Gravity.CENTER
            setTextColor(primaryTextColor)
            setPadding(dp(18), dp(12), dp(18), dp(12))
            background = GradientDrawable().apply {
                setColor(glassColor)
                setStroke(dp(1), rimColor)
                cornerRadius = dp(20).toFloat()
            }
        }
        layout.addView(
            badge,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { bottomMargin = dp(26) },
        )

        val timeRing = FrameLayout(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(glassColor)
                setStroke(dp(4), rimColor)
            }
        }
        val clock = TextClock(this).apply {
            format12Hour = "HH:mm"
            format24Hour = "HH:mm"
            gravity = Gravity.CENTER
            textSize = 40f
            setTextColor(primaryTextColor)
            setTypeface(typeface, android.graphics.Typeface.BOLD)
        }
        timeRing.addView(
            clock,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
            ),
        )
        layout.addView(
            timeRing,
            LinearLayout.LayoutParams(dp(220), dp(220)).apply {
                bottomMargin = dp(28)
            },
        )

        val title = TextView(this).apply {
            text = alarmLabel
            textSize = 22f
            gravity = Gravity.CENTER
            setTextColor(primaryTextColor)
            setTypeface(typeface, android.graphics.Typeface.BOLD)
        }
        layout.addView(
            title,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { bottomMargin = dp(8) },
        )

        val instruction = TextView(this).apply {
            text = if (alarmType == "task") {
                "Your scheduled task is ready."
            } else {
                "Your wake-up alarm is ringing."
            }
            textSize = 15f
            gravity = Gravity.CENTER
            setTextColor(secondaryTextColor)
        }
        layout.addView(
            instruction,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { bottomMargin = dp(22) },
        )

        if (alarmType == "task") {
            layout.addView(
                actionButton(
                    "Start task",
                    accentColor,
                    0xFFFFFFFF.toInt(),
                    onClick = { startTask() },
                ),
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    dp(56),
                ).apply { bottomMargin = dp(12) },
            )
            layout.addView(
                actionButton(
                    "Cancel task",
                    glassColor,
                    if (isNight) accentColor else 0xFFD9483B.toInt(),
                    accentColor,
                    onClick = { cancelTask() },
                ),
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    dp(54),
                ).apply { bottomMargin = dp(8) },
            )
            addSnoozeAction(layout, "Snooze task", secondaryTextColor)
        } else {
            layout.addView(
                actionButton(
                    "Stop",
                    accentColor,
                    0xFFFFFFFF.toInt(),
                    onClick = { stopAlarm() },
                ),
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    dp(56),
                ).apply { bottomMargin = dp(12) },
            )
            addSnoozeAction(layout, "Snooze", secondaryTextColor)
        }
        setContentView(layout)
        startLoopingTone()
        startVibration()
    }

    private fun addSnoozeAction(
        layout: LinearLayout,
        label: String,
        textColor: Int,
    ) {
        val snooze = TextView(this).apply {
            text = "$label 9 min"
            textSize = 15f
            gravity = Gravity.CENTER
            setTextColor(textColor)
            setPadding(dp(12), dp(10), dp(12), dp(10))
            setOnClickListener {
                AlarmScheduler.scheduleSnooze(
                    applicationContext,
                    9,
                    alarmLabel,
                    toneId,
                    alarmType,
                    taskDate,
                )
                stopAlarm()
            }
        }
        layout.addView(
            snooze,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ),
        )
    }

    private fun cancelTask() {
        val date = taskDate
        if (date.isNullOrBlank()) {
            Toast.makeText(this, "This task cannot be removed from the calendar.", Toast.LENGTH_LONG)
                .show()
            return
        }
        try {
            AlarmScheduler.cancelTask(applicationContext, date)
            stopAlarm()
        } catch (error: IllegalArgumentException) {
            showCancelTaskError(error)
        } catch (error: IllegalStateException) {
            showCancelTaskError(error)
        } catch (error: org.json.JSONException) {
            showCancelTaskError(error)
        }
    }

    private fun showCancelTaskError(error: Exception) {
        Log.e("RemindMeAlarm", "Could not cancel task from calendar", error)
        Toast.makeText(this, "Could not remove task from calendar.", Toast.LENGTH_LONG)
            .show()
    }

    private fun startTask() {
        packageManager.getLaunchIntentForPackage(packageName)?.let { launchIntent ->
            launchIntent.addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP,
            )
            startActivity(launchIntent)
        }
        stopAlarm(removeTask = false)
    }

    private fun startLoopingTone() {
        val resourceId = resources.getIdentifier(toneId, "raw", packageName)
        val player = if (resourceId != 0) {
            MediaPlayer.create(this, resourceId)
        } else {
            null
        }
        mediaPlayer = player?.apply {
            setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
            )
            isLooping = true
            setVolume(1f, 1f)
            start()
        }
        Log.d(
            "RemindMeAlarm",
            "TONE playback started=$resourceId volumeStream=${AudioManager.STREAM_ALARM}",
        )
    }

    private fun stopAlarm(removeTask: Boolean = true) {
        vibrator?.cancel()
        vibrator = null
        mediaPlayer?.stop()
        mediaPlayer?.release()
        mediaPlayer = null
        wakeLock?.release()
        wakeLock = null
        if (removeTask) finishAndRemoveTask() else finish()
    }

    override fun onDestroy() {
        vibrator?.cancel()
        vibrator = null
        mediaPlayer?.stop()
        mediaPlayer?.release()
        mediaPlayer = null
        super.onDestroy()
    }
}
