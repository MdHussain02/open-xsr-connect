package com.motocompanion.moto_companion

import android.Manifest
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import android.telephony.PhoneStateListener
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.concurrent.Executors

/**
 * Bridge between Android phone state (notifications, calls, battery, signal)
 * and Flutter.
 *
 *  - MethodChannel `xsr/phone`        – queries & settings shortcuts
 *  - EventChannel  `xsr/phone_events` – notification + call-state events
 */
object PhoneBridge {
    private const val METHODS = "xsr/phone"
    private const val EVENTS = "xsr/phone_events"

    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private var appContext: Context? = null

    @Volatile var listenerConnected = false
    @Volatile var lastCallerName: String? = null

    private var callWatcher: Any? = null
    private var lastCallState = TelephonyManager.CALL_STATE_IDLE

    fun attach(engine: FlutterEngine, context: Context) {
        appContext = context.applicationContext
        val messenger = engine.dartExecutor.binaryMessenger

        MethodChannel(messenger, METHODS).setMethodCallHandler { call, result ->
            val ctx = appContext!!
            when (call.method) {
                "isListenerEnabled" -> result.success(isListenerEnabled(ctx))
                "openListenerSettings" -> {
                    val i = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    if (Build.VERSION.SDK_INT >= 30) {
                        // Jump straight to our row where the OEM supports it.
                        val detail = Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                            .putExtra(
                                Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                                ComponentName(ctx, PhoneEventsListener::class.java).flattenToString(),
                            )
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        try { ctx.startActivity(detail) } catch (_: Exception) { ctx.startActivity(i) }
                    } else {
                        ctx.startActivity(i)
                    }
                    result.success(null)
                }
                "hasPhoneStatePermission" -> result.success(hasPhoneState(ctx))
                "startCallWatch" -> { startCallWatch(ctx); result.success(hasPhoneState(ctx)) }
                "stopCallWatch" -> { stopCallWatch(ctx); result.success(null) }
                "batteryPercent" -> {
                    val bm = ctx.getSystemService(Context.BATTERY_SERVICE) as BatteryManager
                    result.success(bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY))
                }
                "signalLevel" -> {
                    // 0..4, no permission needed on API 28+.
                    val tm = ctx.getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
                    val level = if (Build.VERSION.SDK_INT >= 28) tm.signalStrength?.level else null
                    result.success(level ?: -1)
                }
                "ensureBond" -> ensureBond(ctx, call.arguments as String) { result.success(it) }
                "logCreate" -> onFileThread(result) { createLog(ctx, call.arguments as String) }
                "logAppend" -> onFileThread(result) {
                    appendLog(ctx, call.argument<String>("uri")!!, call.argument<String>("text")!!)
                    null
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, EVENTS).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) { sink = events }
            override fun onCancel(arguments: Any?) { sink = null }
        })
    }

    fun detach() {
        appContext?.let { stopCallWatch(it) }
        sink = null
    }

    /** Thread-safe: may be called from the listener service's binder thread. */
    fun emit(event: Map<String, Any?>) {
        main.post { sink?.success(event) }
    }

    private fun isListenerEnabled(ctx: Context): Boolean =
        NotificationManagerCompat.getEnabledListenerPackages(ctx).contains(ctx.packageName)

    private fun hasPhoneState(ctx: Context) =
        ContextCompat.checkSelfPermission(ctx, Manifest.permission.READ_PHONE_STATE) ==
            PackageManager.PERMISSION_GRANTED

    // -------------------------------------------------------------- log files

    private val files = Executors.newSingleThreadExecutor()

    private fun onFileThread(result: MethodChannel.Result, work: () -> Any?) {
        files.execute {
            try {
                val r = work()
                main.post { result.success(r) }
            } catch (e: Exception) {
                main.post { result.error("log", e.message ?: e.toString(), null) }
            }
        }
    }

    /** New file in Downloads/XSR Logger (no storage permission needed); returns its uri. */
    private fun createLog(ctx: Context, name: String): String {
        if (Build.VERSION.SDK_INT >= 29) {
            val v = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, "text/plain")
                put(MediaStore.MediaColumns.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/XSR Logger")
            }
            val uri = ctx.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, v)
                ?: throw IOException("could not create $name")
            return uri.toString()
        }
        // Android 9 and older would need the storage permission: use the app's own folder.
        val dir = File(ctx.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), "XSR Logger")
        dir.mkdirs()
        return Uri.fromFile(File(dir, name)).toString()
    }

    private fun appendLog(ctx: Context, uri: String, text: String) {
        val u = Uri.parse(uri)
        val out = if (u.scheme == "file") {
            FileOutputStream(File(u.path!!), true)
        } else {
            ctx.contentResolver.openOutputStream(u, "wa") ?: throw IOException("could not open the log")
        }
        out.use { it.write(text.toByteArray()) }
    }

    // --------------------------------------------------------------- pairing

    /** Pairs with the bike if it isn't yet; [done] is called once, on the main thread. */
    private fun ensureBond(ctx: Context, address: String, done: (String) -> Unit) {
        var finished = false
        var receiver: BroadcastReceiver? = null
        fun finish(what: String) {
            if (finished) return
            finished = true
            receiver?.let { try { ctx.unregisterReceiver(it) } catch (_: Exception) {} }
            done(what)
        }
        try {
            val adapter = (ctx.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter
            val device = adapter?.getRemoteDevice(address) ?: return finish("no Bluetooth")
            if (device.bondState == BluetoothDevice.BOND_BONDED) return finish("already bonded")

            receiver = object : BroadcastReceiver() {
                override fun onReceive(c: Context, i: Intent) {
                    @Suppress("DEPRECATION")
                    val d = i.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
                    if (d?.address != address) return
                    when (i.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, -1)) {
                        BluetoothDevice.BOND_BONDED -> finish("bonded")
                        BluetoothDevice.BOND_NONE -> finish("refused or failed")
                    }
                }
            }
            // Exported: the broadcast comes from the Bluetooth app, not the system uid.
            ContextCompat.registerReceiver(
                ctx, receiver,
                IntentFilter(BluetoothDevice.ACTION_BOND_STATE_CHANGED),
                ContextCompat.RECEIVER_EXPORTED,
            )
            if (device.bondState != BluetoothDevice.BOND_BONDING && !device.createBond()) {
                finish("could not start")
            }
            main.postDelayed({ finish("timed out") }, 35_000L)
        } catch (e: Exception) {
            finish("failed: ${e.message}")
        }
    }

    // ----------------------------------------------------------------- calls

    private fun onCallState(state: Int) {
        val prev = lastCallState
        lastCallState = state
        val name = when (state) {
            TelephonyManager.CALL_STATE_RINGING -> "ringing"
            TelephonyManager.CALL_STATE_OFFHOOK -> "active"
            else -> "idle"
        }
        // Ringing → idle without being answered = missed call.
        val missed = prev == TelephonyManager.CALL_STATE_RINGING &&
            state == TelephonyManager.CALL_STATE_IDLE
        // The dialer posts its notification a moment after the state
        // change, so give the caller name a beat to arrive.
        main.postDelayed({
            emit(
                mapOf(
                    "kind" to "call",
                    "state" to name,
                    "missed" to missed,
                    "caller" to (lastCallerName ?: ""),
                )
            )
            if (state == TelephonyManager.CALL_STATE_IDLE) lastCallerName = null
        }, if (state == TelephonyManager.CALL_STATE_RINGING) 400L else 0L)
    }

    private fun startCallWatch(ctx: Context) {
        if (callWatcher != null || !hasPhoneState(ctx)) return
        val tm = ctx.getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
        if (Build.VERSION.SDK_INT >= 31) {
            val cb = object : TelephonyCallback(), TelephonyCallback.CallStateListener {
                override fun onCallStateChanged(state: Int) = onCallState(state)
            }
            tm.registerTelephonyCallback(ContextCompat.getMainExecutor(ctx), cb)
            callWatcher = cb
        } else {
            @Suppress("DEPRECATION")
            val l = object : PhoneStateListener() {
                @Deprecated("Deprecated in Java")
                override fun onCallStateChanged(state: Int, phoneNumber: String?) = onCallState(state)
            }
            @Suppress("DEPRECATION")
            tm.listen(l, PhoneStateListener.LISTEN_CALL_STATE)
            callWatcher = l
        }
    }

    private fun stopCallWatch(ctx: Context) {
        val w = callWatcher ?: return
        val tm = ctx.getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
        if (Build.VERSION.SDK_INT >= 31 && w is TelephonyCallback) {
            tm.unregisterTelephonyCallback(w)
        } else if (w is PhoneStateListener) {
            @Suppress("DEPRECATION")
            tm.listen(w, PhoneStateListener.LISTEN_NONE)
        }
        callWatcher = null
    }
}
