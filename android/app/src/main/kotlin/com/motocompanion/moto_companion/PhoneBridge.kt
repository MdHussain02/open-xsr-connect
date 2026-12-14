package com.motocompanion.moto_companion

import android.Manifest
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.telephony.PhoneStateListener
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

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
