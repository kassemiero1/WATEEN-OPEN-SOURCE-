package com.wateen.app.alarm

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import com.wateen.app.MainActivity
import com.wateen.app.R
import com.wateen.app.WateenApp
import com.wateen.app.design.WateenTheme
import com.wateen.app.settings.LocalChoices
import com.wateen.shared.time.Moment

/** Keeps the phone awake while the alarm rings, and opens the check over the lock screen. */
class WakeService : Service() {
    private var awake: PowerManager.WakeLock? = null
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val app = application as WateenApp
        val words = app.words
        val ring = app.waker.ring.value
        getSystemService(NotificationManager::class.java).createNotificationChannel(NotificationChannel("wake", words.tr("Alarm on the phone"), NotificationManager.IMPORTANCE_HIGH).apply {
            description = words.tr("Rings at your wake-up time."); setSound(null, null); enableVibration(false); setBypassDnd(true); lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        })
        val show = PendingIntent.getActivity(this, 2, Intent(this, WakeActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE)
        val notice = NotificationCompat.Builder(this, "wake").setSmallIcon(R.drawable.notice_mark).setContentTitle(words.tr("Good morning"))
            .setContentText(words.tr(if (ring?.check != false) "Open Wateen and breathe to stop the alarm." else "Time to wake up."))
            .setCategory(NotificationCompat.CATEGORY_ALARM).setPriority(NotificationCompat.PRIORITY_MAX).setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true).setContentIntent(show).setFullScreenIntent(show, true).build()
        try {
            ServiceCompat.startForeground(this, 2, notice, if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED else 0)
        } catch (e: Exception) { app.log.add("alarm in the background refused: ${e.javaClass.simpleName}") }
        if (ring == null || ring.practice) { stopSelf(); return START_NOT_STICKY }
        if (awake == null) awake = getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "wateen:alarm").apply { acquire((Waker.LIMIT * 1000).toLong() + 60_000) }
        // Started again by Android after it closed the app.
        if (intent == null) app.waker.carryOn()
        return START_STICKY
    }

    override fun onDestroy() { awake?.run { if (isHeld) release() }; super.onDestroy() }
}

/** The wake-up check, or a plain Stop when the check is off. It shows over the lock screen, so nothing else of Wateen's is here. */
class WakeActivity : ComponentActivity() {
    private val wateen get() = application as WateenApp
    private var finished by mutableStateOf(false)

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        val waker = wateen.waker
        val began = waker.ring.value ?: return finish()
        setContent {
            WateenTheme(wateen.words, when (wateen.choices.appearance) { "light" -> false; "dark" -> true; else -> isSystemInDarkTheme() }) {
                CompositionLocalProvider(LocalChoices provides wateen.choices) {
                    val ring by waker.ring.collectAsState(began)
                    // It gave up, or was ended elsewhere.
                    LaunchedEffect(ring) { if (ring == null && !finished) finish() }
                    val done = { finished = true; waker.finish() }
                    if (!(ring ?: began).check) RingingPage(began.since, done = { done(); finish() })
                    else WakeCheck(closable = ring?.practice == true, plan = { wateen.choices.plan(Moment.now(), waker.week, wateen.food.doses) }, soften = waker::soften, done = done,
                        close = { waker.endPractice(); finish() }, start = { startActivity(Intent(this, MainActivity::class.java)); finish() })
                }
            }
        }
    }

    /** A try-out ends when you leave it; a real alarm goes on. */
    override fun onStop() { super.onStop(); if (!isChangingConfigurations) wateen.waker.endPractice(); if (finished) finish() }

    /** The volume keys don't quiet a real alarm. */
    override fun dispatchKeyEvent(e: KeyEvent): Boolean {
        val ring = wateen.waker.ring.value
        if (ring != null && !ring.practice && e.keyCode in setOf(KeyEvent.KEYCODE_VOLUME_DOWN, KeyEvent.KEYCODE_VOLUME_MUTE, KeyEvent.KEYCODE_VOLUME_UP)) return true
        return super.dispatchKeyEvent(e)
    }
}
