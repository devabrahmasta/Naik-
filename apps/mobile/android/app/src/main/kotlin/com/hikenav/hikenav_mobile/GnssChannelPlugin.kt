package com.hikenav.hikenav_mobile

import android.Manifest
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.GnssStatus
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Plugin native yang mengelola empat channel komunikasi antara Kotlin dan Flutter (Dart):
 *
 * - [METHOD_CHANNEL_NAME]   : kontrol izin, pengaturan lokasi, monitoring, dan TrackingService
 * - [FIX_CHANNEL_NAME]      : aliran fix GNSS mentah dari GPS_PROVIDER (EventChannel)
 * - [STATUS_CHANNEL_NAME]   : aliran status satelit GnssStatus (US-01) (EventChannel)
 * - [COMPASS_CHANNEL_NAME]  : aliran derajat azimuth dari sensor magnetometer (EventChannel)
 *
 * Menggunakan LocationManager.GPS_PROVIDER (non-fused) sesuai PRD Bagian 4.
 */
class GnssChannelPlugin(private val context: Context) : MethodChannel.MethodCallHandler {

    companion object {
        const val METHOD_CHANNEL_NAME = "com.hikenav/gnss_control"
        const val FIX_CHANNEL_NAME = "com.hikenav/gnss_fix_stream"
        const val STATUS_CHANNEL_NAME = "com.hikenav/gnss_status_stream"
        const val COMPASS_CHANNEL_NAME = "com.hikenav/compass_stream"
        const val COMPASS_READING_CHANNEL_NAME = "com.hikenav/compass_reading_stream"
        const val BATTERY_CHANNEL_NAME = "com.hikenav/battery_stream"

        private const val MIN_INTERVAL_MS = 2000L // L0 PRD: interval sampel 2 dtk
        private const val MIN_DISTANCE_M = 0f     // Semua fix dikirim; gating dilakukan di Dart/geo_core
        private const val REQUEST_CODE_LOCATION = 4001
        private const val REQUEST_CODE_NOTIFICATION = 4002
        private const val COMPASS_FILTER_ALPHA = 0.18f
        private const val COMPASS_MIN_EMIT_INTERVAL_MS = 50L
    }

    private val locationManager: LocationManager =
        context.getSystemService(Context.LOCATION_SERVICE) as LocationManager
    private val sensorManager: SensorManager =
        context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val mainHandler = Handler(Looper.getMainLooper())

    private var activity: Activity? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null

    private var fixEventSink: EventChannel.EventSink? = null
    private var statusEventSink: EventChannel.EventSink? = null
    private var compassEventSink: EventChannel.EventSink? = null
    private var compassReadingEventSink: EventChannel.EventSink? = null

    private var isLocationUpdatesActive = false
    private var isGnssStatusActive = false
    private var isMonitoringActive = false
    private var isTrackingActive = false

    private var latestSatellitesUsed = 0
    private var latestSatellitesVisible = 0
    private var latestCompassAccuracy = SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM
    private var latestAzimuthDeg: Double? = null
    private var lastCompassEmitMs = 0L
    private var hasGravitySample = false
    private var hasGeomagneticSample = false

    init {
        isTrackingActive = TrackingService.isServiceRunning
        TrackingService.fixListener = { location ->
            val sink = fixEventSink
            if (sink != null) {
                val fixMap = locationToMap(location)
                mainHandler.post {
                    fixEventSink?.success(fixMap)
                }
                true
            } else {
                false
            }
        }
    }

    fun attachActivity(activity: Activity?) {
        this.activity = activity
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        grantResults: IntArray
    ): Boolean {
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        return when (requestCode) {
            REQUEST_CODE_LOCATION -> {
                pendingPermissionResult?.success(granted)
                pendingPermissionResult = null
                if (granted && (isMonitoringActive || isTrackingActive)) {
                    ensureLocationUpdatesStarted()
                }
                true
            }
            REQUEST_CODE_NOTIFICATION -> {
                pendingNotificationPermissionResult?.success(granted)
                pendingNotificationPermissionResult = null
                true
            }
            else -> false
        }
    }

    // -------------------------------------------------------------------------
    // LocationListener: GPS_PROVIDER (non-fused, sesuai PRD)
    // -------------------------------------------------------------------------
    private val locationListener = LocationListener { location ->
        val fixMap = locationToMap(location)
        mainHandler.post {
            fixEventSink?.success(fixMap)
        }
    }

    // -------------------------------------------------------------------------
    // GnssStatus.Callback: data satelit (US-01)
    // -------------------------------------------------------------------------
    private var gnssStatusCallback: GnssStatus.Callback? = null

    // -------------------------------------------------------------------------
    // SensorEventListener: Magnetometer + Accelerometer -> Azimuth (US-11)
    // -------------------------------------------------------------------------
    private val gravity = FloatArray(3)
    private val geomagnetic = FloatArray(3)

    private fun lowPassFilter(input: FloatArray, output: FloatArray) {
        for (i in 0 until 3) {
            output[i] = output[i] + COMPASS_FILTER_ALPHA * (input[i] - output[i])
        }
    }

    private fun emitCompassReading(force: Boolean = false) {
        val now = System.currentTimeMillis()
        if (!force && now - lastCompassEmitMs < COMPASS_MIN_EMIT_INTERVAL_MS) return
        lastCompassEmitMs = now

        val available = hasCompassSensors()
        val azimuth = latestAzimuthDeg
        val readingMap = HashMap<String, Any?>(4).apply {
            put("azimuthDegrees", if (available) azimuth else null)
            put("accuracy", if (available) latestCompassAccuracy else -1)
            put("hasMagnetometer", available)
            put("timestamp", now)
        }

        mainHandler.post {
            if (available && azimuth != null) {
                compassEventSink?.success(azimuth)
            }
            compassReadingEventSink?.success(readingMap)
        }
    }

    private val sensorListener = object : SensorEventListener {
        override fun onSensorChanged(event: SensorEvent) {
            when (event.sensor.type) {
                Sensor.TYPE_ACCELEROMETER -> {
                    if (!hasGravitySample) {
                        System.arraycopy(event.values, 0, gravity, 0, 3)
                        hasGravitySample = true
                    } else {
                        lowPassFilter(event.values, gravity)
                    }
                }
                Sensor.TYPE_MAGNETIC_FIELD -> {
                    if (!hasGeomagneticSample) {
                        System.arraycopy(event.values, 0, geomagnetic, 0, 3)
                        hasGeomagneticSample = true
                    } else {
                        lowPassFilter(event.values, geomagnetic)
                    }
                }
            }
            if (!hasGravitySample || !hasGeomagneticSample) return

            val rotationMatrix = FloatArray(9)
            if (SensorManager.getRotationMatrix(rotationMatrix, null, gravity, geomagnetic)) {
                val orientation = FloatArray(3)
                SensorManager.getOrientation(rotationMatrix, orientation)
                latestAzimuthDeg = ((Math.toDegrees(orientation[0].toDouble()) + 360) % 360)
                emitCompassReading()
            }
        }

        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
            if (sensor?.type == Sensor.TYPE_MAGNETIC_FIELD) {
                latestCompassAccuracy = accuracy
                emitCompassReading(force = true)
            }
        }
    }

    // -------------------------------------------------------------------------
    // MethodChannel.MethodCallHandler
    // -------------------------------------------------------------------------
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getGnssState" -> {
                isTrackingActive = TrackingService.isServiceRunning
                result.success(
                    mapOf(
                        "hasPermission" to hasLocationPermission(),
                        "hasNotificationPermission" to hasNotificationPermission(),
                        "isGpsEnabled" to isGpsEnabled(),
                        "isTracking" to isTrackingActive,
                        "isMonitoring" to isMonitoringActive,
                        "hasMagnetometer" to hasCompassSensors()
                    )
                )
            }
            "requestNotificationPermission" -> {
                if (hasNotificationPermission()) {
                    result.success(true)
                    return
                }
                val currentActivity = activity
                if (currentActivity == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                    result.success(Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU)
                    return
                }
                pendingNotificationPermissionResult?.success(false)
                pendingNotificationPermissionResult = result
                ActivityCompat.requestPermissions(
                    currentActivity,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    REQUEST_CODE_NOTIFICATION
                )
            }
            "requestLocationPermission" -> {
                if (hasLocationPermission()) {
                    result.success(true)
                    return
                }
                val currentActivity = activity
                if (currentActivity == null) {
                    result.success(false)
                    return
                }
                pendingPermissionResult?.success(false)
                pendingPermissionResult = result
                ActivityCompat.requestPermissions(
                    currentActivity,
                    arrayOf(
                        Manifest.permission.ACCESS_FINE_LOCATION,
                        Manifest.permission.ACCESS_COARSE_LOCATION
                    ),
                    REQUEST_CODE_LOCATION
                )
            }
            "openLocationSettings" -> {
                val intent = Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.startActivity(intent)
                result.success(true)
            }
            "openAppSettings" -> {
                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.fromParts("package", context.packageName, null)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.startActivity(intent)
                result.success(true)
            }
            "startGnssMonitoring" -> {
                isMonitoringActive = true
                ensureLocationUpdatesStarted()
                startCompassUpdates()
                result.success(hasLocationPermission() && isGpsEnabled())
            }
            "stopGnssMonitoring" -> {
                isMonitoringActive = false
                if (!isTrackingActive) {
                    stopLocationUpdates()
                    stopCompassUpdates()
                }
                result.success(true)
            }
            "startTrackingService" -> {
                isTrackingActive = true
                // TrackingService memegang listener GPS_PROVIDER agar tetap hidup bila Activity mati.
                stopLocationUpdatesOnly()
                ensureLocationUpdatesStarted()
                startCompassUpdates()
                val intent = Intent(context, TrackingService::class.java).apply {
                    action = TrackingService.ACTION_START
                }
                ContextCompat.startForegroundService(context, intent)
                result.success(true)
            }
            "stopTrackingService" -> {
                isTrackingActive = false
                val intent = Intent(context, TrackingService::class.java).apply {
                    action = TrackingService.ACTION_STOP
                }
                context.startService(intent)
                if (!isMonitoringActive) {
                    stopLocationUpdates()
                    stopCompassUpdates()
                } else {
                    ensureLocationUpdatesStarted()
                }
                result.success(true)
            }
            "updateTrackingNotification" -> {
                val text = call.argument<String>("text")
                if (TrackingService.isServiceRunning && text != null) {
                    val intent = Intent(context, TrackingService::class.java).apply {
                        action = TrackingService.ACTION_UPDATE_NOTIFICATION
                        putExtra(TrackingService.EXTRA_NOTIFICATION_TEXT, text)
                    }
                    context.startService(intent)
                }
                result.success(true)
            }
            "drainPendingTrackingFixes" -> {
                result.success(TrackingService.drainPendingFixes(context))
            }
            "getBatteryState" -> {
                result.success(readBatteryState())
            }
            else -> result.notImplemented()
        }
    }

    // -------------------------------------------------------------------------
    // EventChannel StreamHandlers
    // -------------------------------------------------------------------------
    inner class FixStreamHandler : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            fixEventSink = events
        }

        override fun onCancel(arguments: Any?) {
            fixEventSink = null
        }
    }

    inner class StatusStreamHandler : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            statusEventSink = events
        }

        override fun onCancel(arguments: Any?) {
            statusEventSink = null
        }
    }

    inner class CompassStreamHandler : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            compassEventSink = events
        }

        override fun onCancel(arguments: Any?) {
            compassEventSink = null
        }
    }

    inner class CompassReadingStreamHandler : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            compassReadingEventSink = events
            emitCompassReading(force = true)
        }

        override fun onCancel(arguments: Any?) {
            compassReadingEventSink = null
        }
    }

    inner class BatteryStreamHandler : EventChannel.StreamHandler {
        private var receiver: BroadcastReceiver? = null
        private var lastLevel: Int? = null
        private var lastCharging: Boolean? = null

        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            if (events == null) return
            emitBatteryState(readBatteryState(), events, force = true)

            val batteryReceiver = object : BroadcastReceiver() {
                override fun onReceive(ctx: Context?, intent: Intent?) {
                    val state = readBatteryState(intent)
                    emitBatteryState(state, events, force = false)
                }
            }
            receiver = batteryReceiver
            val filter = IntentFilter(Intent.ACTION_BATTERY_CHANGED)
            ContextCompat.registerReceiver(
                context,
                batteryReceiver,
                filter,
                ContextCompat.RECEIVER_NOT_EXPORTED
            )
        }

        override fun onCancel(arguments: Any?) {
            receiver?.let {
                try {
                    context.unregisterReceiver(it)
                } catch (_: IllegalArgumentException) {
                    // Receiver sudah dilepas sebelumnya.
                }
            }
            receiver = null
            lastLevel = null
            lastCharging = null
        }

        private fun emitBatteryState(
            state: Map<String, Any>,
            events: EventChannel.EventSink,
            force: Boolean
        ) {
            val level = state["levelPercent"] as Int
            val charging = state["isCharging"] as Boolean
            if (!force && level == lastLevel && charging == lastCharging) return
            lastLevel = level
            lastCharging = charging
            mainHandler.post {
                events.success(state)
            }
        }
    }

    // -------------------------------------------------------------------------
    // Location & GnssStatus updates
    // -------------------------------------------------------------------------
    private fun ensureLocationUpdatesStarted() {
        if (!hasLocationPermission() || !isGpsEnabled()) return

        if (!isTrackingActive && !isLocationUpdatesActive) {
            @Suppress("MissingPermission")
            locationManager.requestLocationUpdates(
                LocationManager.GPS_PROVIDER,
                MIN_INTERVAL_MS,
                MIN_DISTANCE_M,
                locationListener,
                Looper.getMainLooper()
            )
            isLocationUpdatesActive = true
        }

        if (!isGnssStatusActive) {
            val callback = object : GnssStatus.Callback() {
                override fun onSatelliteStatusChanged(status: GnssStatus) {
                    val snapshotMap = gnssStatusToMap(status)
                    mainHandler.post {
                        statusEventSink?.success(snapshotMap)
                    }
                }
            }
            gnssStatusCallback = callback

            @Suppress("MissingPermission")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                locationManager.registerGnssStatusCallback(context.mainExecutor, callback)
            } else {
                @Suppress("DEPRECATION")
                locationManager.registerGnssStatusCallback(callback, mainHandler)
            }
            isGnssStatusActive = true
        }
    }

    private fun stopLocationUpdatesOnly() {
        if (!isLocationUpdatesActive) return
        locationManager.removeUpdates(locationListener)
        isLocationUpdatesActive = false
    }

    private fun stopLocationUpdates() {
        stopLocationUpdatesOnly()
        if (isGnssStatusActive) {
            gnssStatusCallback?.let { locationManager.unregisterGnssStatusCallback(it) }
            gnssStatusCallback = null
            isGnssStatusActive = false
        }
    }

    // -------------------------------------------------------------------------
    // Compass updates
    // -------------------------------------------------------------------------
    private fun startCompassUpdates() {
        val accelerometer = sensorManager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        val magnetometer = sensorManager.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
        if (accelerometer != null && magnetometer != null) {
            sensorManager.registerListener(sensorListener, accelerometer, SensorManager.SENSOR_DELAY_UI)
            sensorManager.registerListener(sensorListener, magnetometer, SensorManager.SENSOR_DELAY_UI)
        } else {
            emitCompassReading(force = true)
        }
    }

    private fun stopCompassUpdates() {
        sensorManager.unregisterListener(sensorListener)
        hasGravitySample = false
        hasGeomagneticSample = false
        latestAzimuthDeg = null
    }

    // -------------------------------------------------------------------------
    // Mappers
    // -------------------------------------------------------------------------
    private fun gnssStatusToMap(status: GnssStatus): Map<String, Any> {
        val count = status.satelliteCount
        var usedCount = 0
        val satellites = ArrayList<Map<String, Any>>(count)

        for (i in 0 until count) {
            val used = status.usedInFix(i)
            if (used) usedCount++

            satellites.add(
                mapOf(
                    "svid" to status.getSvid(i),
                    "constellation" to status.getConstellationType(i),
                    "cn0DbHz" to status.getCn0DbHz(i).toDouble(),
                    "azimuthDegrees" to status.getAzimuthDegrees(i).toDouble(),
                    "elevationDegrees" to status.getElevationDegrees(i).toDouble(),
                    "usedInFix" to used,
                    "hasAlmanac" to status.hasAlmanacData(i),
                    "hasEphemeris" to status.hasEphemerisData(i)
                )
            )
        }

        latestSatellitesUsed = usedCount
        latestSatellitesVisible = count

        return mapOf(
            "timestamp" to System.currentTimeMillis(),
            "satellites" to satellites
        )
    }

    private fun locationToMap(loc: Location): Map<String, Any> {
        return TrackingService.locationToMap(
            loc,
            latestSatellitesUsed = latestSatellitesUsed,
            latestSatellitesVisible = latestSatellitesVisible
        )
    }

    private fun hasLocationPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            context, Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            context, Manifest.permission.POST_NOTIFICATIONS
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun isGpsEnabled(): Boolean {
        return locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER)
    }

    private fun readBatteryState(batteryIntent: Intent? = null): Map<String, Any> {
        val intent = batteryIntent ?: context.registerReceiver(
            null,
            IntentFilter(Intent.ACTION_BATTERY_CHANGED)
        )
        val batteryManager =
            context.getSystemService(Context.BATTERY_SERVICE) as? BatteryManager

        val rawLevel = intent?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val rawScale = intent?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
        val levelPercent = if (rawLevel >= 0 && rawScale > 0) {
            ((rawLevel * 100f) / rawScale).toInt().coerceIn(0, 100)
        } else {
            val capacity = batteryManager?.getIntProperty(
                BatteryManager.BATTERY_PROPERTY_CAPACITY
            ) ?: 100
            if (capacity in 0..100) capacity else 100
        }

        val status = intent?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        val plugged = intent?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0
        val isCharging = when (status) {
            BatteryManager.BATTERY_STATUS_CHARGING -> true
            BatteryManager.BATTERY_STATUS_FULL -> plugged != 0
            BatteryManager.BATTERY_STATUS_DISCHARGING,
            BatteryManager.BATTERY_STATUS_NOT_CHARGING -> false
            else -> (plugged != 0) || (batteryManager?.isCharging ?: false)
        }

        return mapOf(
            "levelPercent" to levelPercent,
            "isCharging" to isCharging
        )
    }

    private fun hasCompassSensors(): Boolean {
        return sensorManager.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD) != null &&
            sensorManager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) != null
    }
}
