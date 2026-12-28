package com.wateen.app.band

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.wateen.app.MainActivity
import com.wateen.app.R
import com.wateen.app.WateenApp

/**
 * Keeps the app alive while a band is paired, with a quiet notice, as Android requires. The connection itself is
 * [BandRadio]. A phone may still stop it; the band then gives what was missed at the next sync.
 */
class BandService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val app = application as WateenApp
        val words = app.words
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel("band", words.tr("Band connection"), NotificationManager.IMPORTANCE_MIN).apply {
                description = words.tr("Keeps the band connected so nights and live heart rate are saved."); setShowBadge(false)
            })
        val notice: Notification = NotificationCompat.Builder(this, "band").setSmallIcon(R.drawable.notice_mark)
            .setContentTitle(words.tr("Wateen is keeping your band connected")).setOngoing(true).setSilent(true)
            .setContentIntent(PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)).build()
        try {
            ServiceCompat.startForeground(this, 1, notice, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        } catch (e: Exception) {
            // Bluetooth permission taken away, or Android refused a start from the background.
            app.log.add("background refused: ${e.javaClass.simpleName}")
            stopSelf()
            return START_NOT_STICKY
        }
        app.band.check()
        return START_STICKY
    }

    companion object {
        /** Runs only while a band is paired and Bluetooth is allowed. */
        fun update(c: Context) {
            val app = c.applicationContext as WateenApp
            val intent = Intent(app, BandService::class.java)
            if (app.memory.address == null) { app.stopService(intent); return }
            if (!BandRadio.allowed(app)) return
            try { ContextCompat.startForegroundService(app, intent) } catch (e: IllegalStateException) { app.log.add("background refused: ${e.javaClass.simpleName}") }
        }
    }
}

/** After the phone restarts, the app is updated or the clock is changed. */
class StartAgain : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        val restarted = i.action == Intent.ACTION_BOOT_COMPLETED || i.action == Intent.ACTION_MY_PACKAGE_REPLACED
        // Android forgets the alarms after a restart, and a clock change moves them.
        if (restarted || i.action == Intent.ACTION_TIME_CHANGED || i.action == Intent.ACTION_TIMEZONE_CHANGED) (c.applicationContext as WateenApp).waker.schedule()
        if (restarted) BandService.update(c)
    }
}
