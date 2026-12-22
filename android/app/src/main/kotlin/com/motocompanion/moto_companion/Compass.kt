package com.motocompanion.moto_companion

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.display.DisplayManager
import android.view.Display
import android.view.Surface
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import kotlin.math.atan2

/**
 * EventChannel `xsr/compass`: the direction the phone points, in degrees
 * clockwise from north. Works lying flat, standing in a mount, and sideways.
 */
class Compass(context: Context) : EventChannel.StreamHandler, SensorEventListener {
    private val sensors = context.getSystemService(SensorManager::class.java)
    private val displays = context.getSystemService(DisplayManager::class.java)
    private var sink: EventChannel.EventSink? = null
    private val m = FloatArray(9)

    fun attach(engine: FlutterEngine) {
        EventChannel(engine.dartExecutor.binaryMessenger, "xsr/compass").setStreamHandler(this)
    }

    fun stop() {
        sensors.unregisterListener(this)
        sink = null
    }

    override fun onListen(args: Any?, events: EventChannel.EventSink) {
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
            ?: return events.endOfStream()
        sink = events
        sensors.registerListener(this, sensor, SensorManager.SENSOR_DELAY_UI)
    }

    override fun onCancel(args: Any?) = stop()

    override fun onSensorChanged(e: SensorEvent) {
        SensorManager.getRotationMatrixFromVector(m, e.values)
        // The phone axis that points up on the screen, as it is turned now.
        val (axis, sign) = when (displays.getDisplay(Display.DEFAULT_DISPLAY)?.rotation) {
            Surface.ROTATION_90 -> 0 to 1f
            Surface.ROTATION_180 -> 1 to -1f
            Surface.ROTATION_270 -> 0 to -1f
            else -> 1 to 1f
        }
        // Lying flat, "ahead" is the top of the screen; standing up, it is
        // behind the phone. Their sum is right for both and in between.
        val east = sign * m[axis] - m[2]
        val north = sign * m[3 + axis] - m[5]
        val degrees = Math.toDegrees(atan2(east, north).toDouble())
        sink?.success((degrees + 360) % 360)
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
}
