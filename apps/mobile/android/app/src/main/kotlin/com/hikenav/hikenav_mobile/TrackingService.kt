package com.hikenav.hikenav_mobile

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import org.json.JSONObject
import java.io.File

/**
 * Android Foreground Service tipe "location" (US-04).
 * Memegang listener GPS_PROVIDER dan partial WakeLock secara mandiri agar
 * perekaman tetap berjalan tanpa putus saat layar mati atau Activity dimatikan OS
 * (target PRD K4: tidak ada celah > 10 dtk antar fix saat sinyal baik).
 */
class TrackingService : Service() {

    companion object {
        const val CHANNEL_ID = "hikenav_tracking_channel"
        const val NOTIFICATION_ID = 1001
        const val ACTION_START = "com.hikenav.START_TRACKING"
        const val ACTION_STOP = "com.hikenav.STOP_TRACKING"
        const val ACTION_UPDATE_NOTIFICATION = "com.hikenav.UPDATE_TRACKING_NOTIFICATION"
        const val EXTRA_NOTIFICATION_TEXT = "notification_text"

        private const val MIN_INTERVAL_MS = 2000L
        private const val MIN_DISTANCE_M = 0f
        private const val WAKE_LOCK_TIMEOUT_MS = 8 * 60 * 60 * 1000L
        private const val PENDING_FIXES_FILE = "hikenav_pending_fixes.jsonl"

        private val pendingFileLock = Any()

        @Volatile
        var isServiceRunning: Boolean = false
            private set

        @Volatile
        var fixListener: ((Location) -> Boolean)? = null

        fun locationToMap(
            loc: Location,
            latestSatellitesUsed: Int,
            latestSatellitesVisible: Int
        ): Map<String, Any> {
            val isMockLocation = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                loc.isMock
            } else {
                @Suppress("DEPRECATION")
                loc.isFromMockProvider
            }

            val usedFromExtras = loc.extras?.getInt("satellites", 0) ?: 0
            val satellitesUsed = if (latestSatellitesUsed > 0) latestSatellitesUsed else usedFromExtras

            return mapOf(
                "latitude" to loc.latitude,
                "longitude" to loc.longitude,
                "altitude" to loc.altitude,
                "accuracy" to loc.accuracy.toDouble(),
                "speed" to loc.speed.toDouble(),
                "bearing" to loc.bearing.toDouble(),
                "satellitesUsed" to satellitesUsed,
                "satellitesVisible" to latestSatellitesVisible,
                "timestamp" to loc.time,
                "isMock" to isMockLocation
            )
        }

        fun drainPendingFixes(context: Context): List<Map<String, Any>> {
            val file = File(context.filesDir, PENDING_FIXES_FILE)
            val lines: List<String> = synchronized(pendingFileLock) {
                if (!file.exists()) return emptyList()
                val content = file.readLines()
                file.delete()
                content
            }

            val result = ArrayList<Map<String, Any>>(lines.size)
            for (line in lines) {
                val trimmed = line.trim()
                if (trimmed.isEmpty()) continue
                try {
                    val obj = JSONObject(trimmed)
                    result.add(
                        mapOf(
                            "latitude" to obj.getDouble("latitude"),
                            "longitude" to obj.getDouble("longitude"),
                            "altitude" to obj.getDouble("altitude"),
                            "accuracy" to obj.getDouble("accuracy"),
                            "speed" to obj.getDouble("speed"),
                            "bearing" to obj.getDouble("bearing"),
                            "satellitesUsed" to obj.getInt("satellitesUsed"),
                            "satellitesVisible" to obj.getInt("satellitesVisible"),
                            "timestamp" to obj.getLong("timestamp"),
                            "isMock" to obj.optBoolean("isMock", false)
                        )
                    )
                } catch (_: Exception) {
                    // Lewati baris terpotong bila terjadi gangguan penulisan.
                }
            }
            return result
        }
    }

    private lateinit var locationManager: LocationManager
    private var wakeLock: PowerManager.WakeLock? = null
    private var isLocationListening = false

    private val locationListener = LocationListener { location ->
        val handledByFlutter = fixListener?.invoke(location) ?: false
        if (!handledByFlutter) {
            appendPendingFix(location)
        }
    }

    override fun onCreate() {
        super.onCreate()
        locationManager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START, null -> startForegroundTracking()
            ACTION_UPDATE_NOTIFICATION -> {
                if (isServiceRunning) {
                    val text = intent.getStringExtra(EXTRA_NOTIFICATION_TEXT)
                        ?: "Perekaman jalur berjalan di latar belakang"
                    val manager = getSystemService(NotificationManager::class.java)
                    manager.notify(NOTIFICATION_ID, buildNotification(text))
                }
            }
            ACTION_STOP -> stopForegroundTracking()
        }
        return START_STICKY
    }

    private fun startForegroundTracking() {
        val notification = buildNotification("Perekaman jalur berjalan di latar belakang")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        isServiceRunning = true
        acquireWakeLock()
        startGpsUpdates()
    }

    private fun stopForegroundTracking() {
        isServiceRunning = false
        stopGpsUpdates()
        releaseWakeLock()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun startGpsUpdates() {
        if (isLocationListening) return
        val hasPerm = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        if (!hasPerm || !locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
            return
        }

        @Suppress("MissingPermission")
        locationManager.requestLocationUpdates(
            LocationManager.GPS_PROVIDER,
            MIN_INTERVAL_MS,
            MIN_DISTANCE_M,
            locationListener,
            Looper.getMainLooper()
        )
        isLocationListening = true
    }

    private fun stopGpsUpdates() {
        if (!isLocationListening) return
        locationManager.removeUpdates(locationListener)
        isLocationListening = false
    }

    private fun acquireWakeLock() {
        val current = wakeLock
        if (current != null && current.isHeld) return
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = powerManager.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "HikeNav::TrackingWakeLock"
        ).apply {
            setReferenceCounted(false)
            acquire(WAKE_LOCK_TIMEOUT_MS)
        }
    }

    private fun releaseWakeLock() {
        val current = wakeLock
        if (current != null && current.isHeld) {
            current.release()
        }
        wakeLock = null
    }

    private fun appendPendingFix(location: Location) {
        val map = locationToMap(location, 0, 0)
        val json = JSONObject(map).toString()
        synchronized(pendingFileLock) {
            File(filesDir, PENDING_FIXES_FILE).appendText("$json\n")
        }
    }

    private fun buildNotification(contentText: String): Notification {
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val contentPendingIntent = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("HikeNav Aktif")
            .setContentText(contentText)
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setContentIntent(contentPendingIntent)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .build()
    }

    private fun createNotificationChannel() {
        val channel = NotificationChannel(
            CHANNEL_ID,
            "HikeNav Perekaman",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Notifikasi permanen saat perekaman jalur aktif"
        }
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(channel)
    }

    override fun onDestroy() {
        isServiceRunning = false
        stopGpsUpdates()
        releaseWakeLock()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
