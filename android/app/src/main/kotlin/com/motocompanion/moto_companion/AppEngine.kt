package com.motocompanion.moto_companion

import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor

/**
 * The one running copy of the app's Dart side. The screen and [BikeService]
 * share it, so the bike stays connected after the screen is closed.
 * Main thread only.
 */
object AppEngine {
    var engine: FlutterEngine? = null
        private set
    private var compass: Compass? = null
    private var voice: Voice? = null

    fun get(context: Context): FlutterEngine {
        engine?.let { return it }
        val app = context.applicationContext
        val e = FlutterEngine(app)
        engine = e
        PhoneBridge.attach(e, app)
        BackgroundBridge.attach(e, app)
        compass = Compass(app).also { it.attach(e) }
        voice = Voice(app).also { it.attach(e) }
        e.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        return e
    }

    /** Lets go of the engine; whoever calls this makes sure it is destroyed. */
    fun release(): FlutterEngine? {
        val e = engine ?: return null
        engine = null
        PhoneBridge.detach()
        BackgroundBridge.detach()
        compass?.stop()
        compass = null
        voice?.shutdown()
        voice = null
        return e
    }
}
