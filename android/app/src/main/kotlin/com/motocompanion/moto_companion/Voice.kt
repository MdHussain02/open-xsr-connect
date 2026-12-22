package com.motocompanion.moto_companion

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * MethodChannel `xsr/voice`: speaks directions with the phone's own voice,
 * through the speaker or a connected headset. Music gets quieter meanwhile.
 *
 * `speak` answers false when the phone has no working English voice.
 */
class Voice(context: Context) {
    private val app = context.applicationContext
    private val audio = app.getSystemService(AudioManager::class.java)
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()
    private val focus = if (Build.VERSION.SDK_INT >= 26) {
        AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
            .setAudioAttributes(attributes)
            .build()
    } else {
        null
    }

    private var tts: TextToSpeech? = null
    private var ready = false
    private var waiting: Pair<String, MethodChannel.Result>? = null
    @Volatile private var current = 0

    fun attach(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "xsr/voice")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "speak" -> speak(call.arguments as String, result)
                    "stop" -> {
                        stop()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    fun shutdown() {
        stop()
        tts?.shutdown()
        tts = null
        ready = false
    }

    private fun speak(text: String, result: MethodChannel.Result) {
        if (ready) return result.success(say(text))
        // Still starting: only the newest direction matters.
        waiting?.second?.success(true)
        waiting = text to result
        if (tts == null) tts = TextToSpeech(app) { status -> started(status) }
    }

    private fun started(status: Int) {
        val engine = tts
        ready = status == TextToSpeech.SUCCESS && engine != null && prepare(engine)
        val next = waiting
        waiting = null
        if (!ready) {
            Log.w("XsrVoice", "no English voice (status $status)")
            // Try again next time: the rider may have installed a voice.
            engine?.shutdown()
            tts = null
        }
        next?.second?.success(ready && say(next.first))
    }

    private fun prepare(engine: TextToSpeech): Boolean {
        val found = listOf(Locale("en", Locale.getDefault().country), Locale.US)
            .any { engine.setLanguage(it) >= TextToSpeech.LANG_AVAILABLE }
        engine.setAudioAttributes(attributes)
        engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String) = Unit
            override fun onDone(id: String) = ended(id)
            override fun onStop(id: String, interrupted: Boolean) = ended(id)

            @Deprecated("Deprecated in Java")
            override fun onError(id: String) = ended(id)
        })
        return found
    }

    private fun say(text: String): Boolean {
        val id = ++current
        if (Build.VERSION.SDK_INT >= 26) audio.requestAudioFocus(focus!!)
        val ok = tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "$id") == TextToSpeech.SUCCESS
        if (!ok) release()
        return ok
    }

    private fun stop() {
        waiting?.second?.success(true)
        waiting = null
        tts?.stop()
        release()
    }

    /** A direction cut off by a newer one must not bring the music back. */
    private fun ended(id: String) {
        if (id == "$current") release()
    }

    private fun release() {
        if (Build.VERSION.SDK_INT >= 26) audio.abandonAudioFocusRequest(focus!!)
    }
}
