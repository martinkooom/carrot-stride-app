package com.carrotstride.carrot_stride

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.IBinder
import android.os.SystemClock
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.max

class PhoneStepService : Service(), SensorEventListener {
    private val manager by lazy { getSystemService(SensorManager::class.java) }
    private var lastCounter: Int? = null
    private var lastTimestamp: Long? = null
    private var lastDay: String? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val sensor = stepSensor(this)
        if (!hasPermission(this) || sensor == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        startForeground(notificationId, trackingNotification())
        if (tracking) return START_STICKY
        if (!manager.registerListener(this, sensor, SensorManager.SENSOR_DELAY_NORMAL)) {
            stopSelf()
            return START_NOT_STICKY
        }
        tracking = true
        return START_STICKY
    }

    override fun onDestroy() {
        tracking = false
        manager.unregisterListener(this)
        super.onDestroy()
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

    override fun onSensorChanged(event: SensorEvent) {
        val elapsed = SystemClock.elapsedRealtimeNanos()
        val timestamp = event.timestamp.coerceIn(0L, elapsed)
        val current = event.values.firstOrNull() ?: return
        if (!current.isFinite() || current < 0) return
        val count = if (event.sensor.type == Sensor.TYPE_STEP_COUNTER) {
            val value = current.toInt()
            val previous = lastCounter
            val previousTime = lastTimestamp
            lastCounter = value
            lastTimestamp = timestamp
            if (previous == null || previousTime == null) return
            val seconds = ((timestamp - previousTime) / 1_000_000_000).coerceAtLeast(0)
            val delta = value - previous
            if (delta <= 0 || delta > 10 + 5 * seconds) return
            delta
        } else {
            1
        }
        val stepTime = System.currentTimeMillis() - (elapsed - timestamp) / 1_000_000
        val day = Instant.ofEpochMilli(stepTime).atZone(ZoneId.systemDefault()).toLocalDate()
        val key = day.toString()
        val preferences = ledger(this)
        val editor = preferences.edit().putInt(key, preferences.getInt(key, 0) + count)
        if (lastDay != key) {
            val cutoff = LocalDate.now().minusDays(7).toString()
            for (knownDay in preferences.all.keys) {
                if (knownDay < cutoff) editor.remove(knownDay)
            }
            lastDay = key
        }
        editor.apply()
    }

    private fun trackingNotification(): Notification {
        val notifications = getSystemService(NotificationManager::class.java)
        notifications.createNotificationChannel(
            NotificationChannel(channel, "Step tracking", NotificationManager.IMPORTANCE_LOW)
        )
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        return Notification.Builder(this, channel)
            .setSmallIcon(android.R.drawable.ic_menu_directions)
            .setContentTitle("Carrot Stride is tracking steps")
            .setContentText("Tap to open your step settings.")
            .setContentIntent(open)
            .setOngoing(true)
            .build()
    }

    companion object {
        private const val channel = "carrot_stride_steps"
        private const val notificationId = 20

        var tracking = false
            private set

        private fun ledger(context: Context) =
            context.getSharedPreferences("phone_step_totals", Context.MODE_PRIVATE)

        fun stepSensor(context: Context): Sensor? {
            val manager = context.getSystemService(SensorManager::class.java)
            return manager.getDefaultSensor(Sensor.TYPE_STEP_COUNTER, true)
                ?: manager.getDefaultSensor(Sensor.TYPE_STEP_DETECTOR, true)
                ?: manager.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
                ?: manager.getDefaultSensor(Sensor.TYPE_STEP_DETECTOR)
        }

        fun hasPermission(context: Context): Boolean =
            Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
                context.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED

        fun totals(context: Context): Map<String, Int> =
            ledger(context).all.mapNotNull { (key, value) ->
                (value as? Int)?.let { key to it }
            }.toMap()

        fun anchor(context: Context, day: String, credited: Int) {
            if (day != LocalDate.now().toString()) return
            val preferences = ledger(context)
            val baseline = max(preferences.getInt(day, 0), credited)
            preferences.edit().putInt(day, baseline).apply()
        }
    }
}
