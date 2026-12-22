package com.motocompanion.moto_companion

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Keeps the bike connection going without the app on screen.
 *
 * While the bike is away it only runs a low-power Bluetooth search for the
 * saved bike's name. When the bike shows up it wakes the Dart side
 * ([AppEngine]), which connects, and then the dashboard is opened.
 */
class BikeService : Service() {
    private val main = Handler(Looper.getMainLooper())
    private var scanner: BluetoothLeScanner? = null
    private var wakeLock: PowerManager.WakeLock? = null

    /** Grows while the bike is seen but won't connect, so it isn't pestered. */
    private var waitMs = FIRST_WAIT_MS
    private var nextTryAt = 0L

    /** When the bike was last connected; null until the first time. */
    private var lastLinkedAt: Long? = null
    private var linked = false

    private val bluetooth: BluetoothAdapter?
        get() = getSystemService(BluetoothManager::class.java)?.adapter

    private val bluetoothSwitched = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) {
            when (i.getIntExtra(BluetoothAdapter.EXTRA_STATE, -1)) {
                BluetoothAdapter.STATE_ON, BluetoothAdapter.STATE_OFF -> {
                    resetWait()
                    update()
                }
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        running = true
        makeChannels()
        ContextCompat.registerReceiver(
            this, bluetoothSwitched,
            IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED),
            // The Bluetooth app sends it; only the system can.
            ContextCompat.RECEIVER_EXPORTED,
        )
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            val type = if (Build.VERSION.SDK_INT >= 29) {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
            } else {
                0
            }
            ServiceCompat.startForeground(this, STATUS_ID, status(), type)
        } catch (e: Exception) {
            Log.w(TAG, "may not run in the background now", e)
            stopSelf()
            return START_NOT_STICKY
        }
        update()
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        instance = null
        main.removeCallbacksAndMessages(null)
        unregisterReceiver(bluetoothSwitched)
        stopSearch()
        stayAwake(null)
        super.onDestroy()
    }

    /** Matches everything to Bluetooth, the link and the screen as they are now. */
    private fun update() {
        val nowLinked = linkState == "connected"
        if (nowLinked && !linked) {
            val away = lastLinkedAt?.let { SystemClock.elapsedRealtime() - it }
            resetWait()
            // A short dropout on a ride must not pull the rider out of another app.
            if (away == null || away > AWAY_MS) openDashboard()
        }
        if (linked && !nowLinked) lastLinkedAt = SystemClock.elapsedRealtime()
        linked = nowLinked

        when (linkState) {
            "connected" -> stayAwake(0)
            "connecting" -> stayAwake(CONNECT_AWAKE_MS)
            else -> stayAwake(null)
        }
        getSystemService(NotificationManager::class.java).notify(STATUS_ID, status())

        // Retries flip the state quickly, and Android limits how often an app
        // may start a search: let it settle first.
        main.removeCallbacks(search)
        stopSearch()
        if (linkState == "idle" && bluetooth?.isEnabled == true) main.postDelayed(search, SETTLE_MS)
    }

    private fun resetWait() {
        waitMs = FIRST_WAIT_MS
        nextTryAt = 0
    }

    // -------------------------------------------------------------- the search

    private val search = Runnable { startSearch() }

    @SuppressLint("MissingPermission") // checked in mayRun
    private fun startSearch() {
        val names = bikeNames(this)
        if (names.isEmpty() || !mayRun(this)) return
        stopSearch()
        val s = bluetooth?.bluetoothLeScanner ?: return
        val mode = if (MainActivity.onScreen) {
            ScanSettings.SCAN_MODE_LOW_LATENCY
        } else {
            ScanSettings.SCAN_MODE_LOW_POWER
        }
        try {
            s.startScan(
                names.map { ScanFilter.Builder().setDeviceName(it).build() },
                ScanSettings.Builder().setScanMode(mode).build(),
                found,
            )
            scanner = s
            Log.i(TAG, "searching, mode $mode")
        } catch (e: Exception) {
            Log.w(TAG, "search did not start", e)
        }
        // Android slows down or drops searches that run for long.
        main.postDelayed(search, REFRESH_MS)
    }

    @SuppressLint("MissingPermission")
    private fun stopSearch() {
        try {
            scanner?.stopScan(found)
        } catch (e: Exception) {
            Log.w(TAG, "search did not stop cleanly", e) // Bluetooth just went off
        }
        scanner = null
    }

    private val found = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, r: ScanResult) {
            val name = r.scanRecord?.deviceName ?: return
            val now = SystemClock.elapsedRealtime()
            if (scanner == null || linkState != "idle" || now < nextTryAt) return
            nextTryAt = now + waitMs
            waitMs = (waitMs * 2).coerceAtMost(LONGEST_WAIT_MS)
            Log.i(TAG, "bike in range")
            stayAwake(CONNECT_AWAKE_MS)
            AppEngine.get(this@BikeService)
            BackgroundBridge.bikeSeen(r.device.address, name, r.rssi)
        }

        override fun onScanFailed(errorCode: Int) {
            Log.w(TAG, "search failed: $errorCode")
            scanner = null
            main.removeCallbacks(search)
            main.postDelayed(search, RETRY_MS)
        }
    }

    /** Keeps the processor on for [ms] (0: until told otherwise, null: no longer). */
    @SuppressLint("WakelockTimeout")
    private fun stayAwake(ms: Long?) {
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        if (ms == null) return
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "xsr:bike")
            .apply {
                setReferenceCounted(false)
                if (ms > 0) acquire(ms) else acquire()
            }
    }

    // ----------------------------------------------------------- the dashboard

    private fun openIntent() = Intent(this, MainActivity::class.java)
        .setAction(Intent.ACTION_MAIN)
        .addCategory(Intent.CATEGORY_LAUNCHER)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    private fun tap(): PendingIntent = PendingIntent.getActivity(
        this, 0, openIntent(),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    private fun openDashboard() {
        if (MainActivity.onScreen) return
        BackgroundBridge.showDashboard()
        try {
            startActivity(openIntent())
        } catch (e: Exception) {
            Log.w(TAG, "could not open the app", e)
        }
        // Android drops the request silently when the rider hasn't allowed it,
        // and keeps the app behind the lock screen: offer it to tap instead.
        main.postDelayed({
            if (!MainActivity.onScreen && linkState == "connected") {
                getSystemService(NotificationManager::class.java).notify(
                    OPEN_ID,
                    NotificationCompat.Builder(this, OPEN_CHANNEL)
                        .setSmallIcon(R.drawable.ic_stat_bike)
                        .setContentTitle("Your bike is connected")
                        .setContentText("Tap to open the dashboard")
                        .setPriority(NotificationCompat.PRIORITY_HIGH)
                        .setContentIntent(tap())
                        .setAutoCancel(true)
                        .build(),
                )
            }
        }, 2500)
    }

    private fun status(): Notification {
        val text = when {
            bluetooth?.isEnabled != true -> "Bluetooth is off"
            linkState == "connected" -> "Connected to your bike"
            linkState == "connecting" -> "Connecting to your bike"
            else -> "Waiting for your bike"
        }
        return NotificationCompat.Builder(this, STATUS_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_bike)
            .setContentTitle(text)
            .setContentIntent(tap())
            .setOngoing(true)
            .setSilent(true)
            .setShowWhen(false)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .build()
    }

    private fun makeChannels() {
        if (Build.VERSION.SDK_INT < 26) return
        getSystemService(NotificationManager::class.java).createNotificationChannels(
            listOf(
                NotificationChannel(STATUS_CHANNEL, "Bike connection", NotificationManager.IMPORTANCE_LOW)
                    .apply { setShowBadge(false) },
                NotificationChannel(OPEN_CHANNEL, "Bike connected", NotificationManager.IMPORTANCE_HIGH),
            ),
        )
    }

    companion object {
        private const val TAG = "XsrBike"
        private const val STATUS_ID = 1
        private const val OPEN_ID = 2
        private const val STATUS_CHANNEL = "bike_link"
        private const val OPEN_CHANNEL = "bike_open"

        private const val SETTLE_MS = 3_000L
        private const val RETRY_MS = 35_000L
        private const val REFRESH_MS = 20 * 60_000L
        private const val FIRST_WAIT_MS = 5_000L
        private const val LONGEST_WAIT_MS = 5 * 60_000L
        private const val CONNECT_AWAKE_MS = 60_000L
        private const val AWAY_MS = 2 * 60_000L

        private var instance: BikeService? = null
        var running = false
            private set

        /** idle, connecting or connected, as told by the Dart side. */
        private var linkState = "idle"

        private fun prefs(c: Context) = c.getSharedPreferences("bike_service", MODE_PRIVATE)

        fun isEnabled(c: Context) = prefs(c).getBoolean("enabled", true)

        fun setEnabled(c: Context, on: Boolean) {
            prefs(c).edit().putBoolean("enabled", on).apply()
            if (on) start(c) else c.stopService(Intent(c, BikeService::class.java))
        }

        /** The id on the bike's label, or null when none is saved. */
        fun setBike(c: Context, ccuid: String?) {
            prefs(c).edit().putString("ccuid", ccuid).apply()
            linkState = "idle" // the Dart side has only just started
            start(c)
        }

        fun linkChanged(c: Context, state: String, name: String?) {
            linkState = state
            if (state == "connected" && name != null) {
                prefs(c).edit().putString("name", name).apply()
            }
            instance?.update() ?: start(c)
        }

        /** Search harder while the rider is looking, and tidy up. */
        fun screenChanged(c: Context) {
            if (MainActivity.onScreen) {
                c.getSystemService(NotificationManager::class.java).cancel(OPEN_ID)
                instance?.resetWait() ?: start(c)
            }
            instance?.update()
        }

        private fun bikeNames(c: Context): List<String> {
            val ccuid = prefs(c).getString("ccuid", null)
                ?: return listOfNotNull(prefs(c).getString("name", null))
            return setOf(ccuid, ccuid.uppercase()).flatMap { listOf("YCCU_$it", "YSCCU_$it") }
        }

        private fun mayRun(c: Context): Boolean = Build.VERSION.SDK_INT < 31 ||
            listOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN).all {
                ContextCompat.checkSelfPermission(c, it) == PackageManager.PERMISSION_GRANTED
            }

        /** Starts it if the rider wants it, a bike is known and Bluetooth is allowed. */
        fun start(c: Context) {
            if (running || !isEnabled(c) || bikeNames(c).isEmpty() || !mayRun(c)) return
            try {
                ContextCompat.startForegroundService(c, Intent(c, BikeService::class.java))
            } catch (e: Exception) {
                Log.w(TAG, "may not start in the background now", e)
            }
        }
    }
}

/** After a restart, an app update, or any Bluetooth device connecting. */
class BikeWakeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = BikeService.start(context)
}
