package com.motocompanion.moto_companion

import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun provideFlutterEngine(context: Context): FlutterEngine = AppEngine.get(context)

    /** With the background connection on, the app keeps running without a screen. */
    override fun shouldDestroyEngineWithHost() = !BikeService.running

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        if (shouldDestroyEngineWithHost()) AppEngine.release()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onResume() {
        super.onResume()
        onScreen = true
        BikeService.screenChanged(this)
    }

    override fun onPause() {
        onScreen = false
        BikeService.screenChanged(this)
        super.onPause()
    }

    companion object {
        /** The rider is looking at the app right now. */
        var onScreen = false
            private set
    }
}
