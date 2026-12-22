package com.motocompanion.moto_companion

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** MethodChannel `xsr/background`: between the Dart side and [BikeService]. */
object BackgroundBridge {
    private var channel: MethodChannel? = null

    /** A bike found before the Dart side was up; it asks for it once. */
    private var seen: Map<String, Any>? = null

    /** True once Dart has started and listens. */
    private var ready = false

    fun attach(engine: FlutterEngine, app: Context) {
        ready = false
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "xsr/background").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    // Dart is up. Answers the bike that woke the app, if one did.
                    "start" -> {
                        ready = true
                        BikeService.setBike(app, call.arguments as String?)
                        result.success(seen)
                        seen = null
                    }
                    "link" -> {
                        BikeService.linkChanged(
                            app,
                            call.argument<String>("state")!!,
                            call.argument<String>("name"),
                        )
                        result.success(null)
                    }
                    "isEnabled" -> result.success(BikeService.isEnabled(app))
                    "setEnabled" -> {
                        BikeService.setEnabled(app, call.arguments as Boolean)
                        result.success(null)
                    }
                    "hasAutostartPage" -> result.success(
                        app.packageManager.resolveActivity(autostart(), 0) != null,
                    )
                    "openAutostartPage" -> {
                        open(app, autostart())
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    fun detach() {
        channel?.setMethodCallHandler(null)
        channel = null
        ready = false
        seen = null
    }

    fun bikeSeen(id: String, name: String, rssi: Int) {
        val bike = mapOf("id" to id, "name" to name, "rssi" to rssi)
        if (ready) channel?.invokeMethod("bikeSeen", bike) else seen = bike
    }

    fun showDashboard() {
        channel?.invokeMethod("showDashboard", null)
    }

    /** Vivo and iQOO keep a list of apps that may start by themselves. */
    private fun autostart() = Intent("com.iqoo.secure.BGSTARTUPMANAGER")
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    private fun open(app: Context, page: Intent) {
        try {
            app.startActivity(page)
        } catch (e: Exception) {
            if (e !is ActivityNotFoundException && e !is SecurityException) throw e
            app.startActivity(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${app.packageName}"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
    }
}
