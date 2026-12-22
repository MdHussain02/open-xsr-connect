package com.motocompanion.moto_companion

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var compass: Compass? = null
    private var voice: Voice? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PhoneBridge.attach(flutterEngine, this)
        compass = Compass(this).also { it.attach(flutterEngine) }
        voice = Voice(this).also { it.attach(flutterEngine) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        PhoneBridge.detach()
        compass?.stop()
        compass = null
        voice?.shutdown()
        voice = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
