package com.hollybike.hollybike

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/** Use Android's current audio output, including a connected media intercom.
 * No Bluetooth discovery, microphone access or network synthesis. */
internal class NavigationVoice private constructor(context: Context) {
    companion object {
        private var shared: NavigationVoice? = null

        // Two engines can use the same local synthesizer. Only the current
        // guidance owner sends commands. Detaching an Activity must not
        // interrupt an announcement or abandon the service's audio focus.
        fun bind(context: Context, messenger: BinaryMessenger): () -> Unit {
            val voice = shared ?: NavigationVoice(context).also { shared = it }
            val channel = MethodChannel(messenger, "com.hollybike/guidance")
            voice.attach(channel)
            voice.clients++
            return {
                channel.setMethodCallHandler(null)
                if (--voice.clients == 0) {
                    voice.release()
                    voice.main.removeCallbacksAndMessages(null)
                    shared = null
                }
            }
        }

        fun endGuide() { shared?.release() }
    }

    private var clients = 0
    private val app = context.applicationContext
    private val audio = app.getSystemService(AudioManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()
    private var engine: TextToSpeech? = null
    private var pending: MethodChannel.Result? = null
    private var ready = false
    private var generation = 0
    private var serial = 0
    private var playing: String? = null
    private val listener = AudioManager.OnAudioFocusChangeListener { change ->
        if (change < 0) main.post { stop() }
    }
    private val focus = if (Build.VERSION.SDK_INT >= 26) {
        AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
            .setAudioAttributes(attributes).setOnAudioFocusChangeListener(listener).build()
    } else null

    private fun attach(channel: MethodChannel) {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "prepare" -> prepare(result)
                "speak" -> result.success(speak(call.arguments as? String))
                "stop" -> { stop(); result.success(null) }
                "release" -> { release(); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    private fun prepare(result: MethodChannel.Result) {
        if (ready) return result.success(true)
        release()
        pending = result
        val version = generation
        main.postDelayed({ if (version == generation && !ready) release() }, 6000)
        try {
            engine = TextToSpeech(app) { status ->
                main.post {
                    if (generation != version) return@post
                    val tts = engine
                    ready = status == TextToSpeech.SUCCESS && tts != null &&
                        runCatching { configure(tts) }.getOrDefault(false)
                    pending?.success(ready)
                    pending = null
                    if (!ready) release()
                }
            }
        } catch (_: RuntimeException) {
            release()
        }
    }

    private fun configure(tts: TextToSpeech): Boolean {
        val voice = tts.voices.orEmpty().filter {
            it.locale.language == "fr" && !it.isNetworkConnectionRequired &&
                it.features?.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED) != true
        }.maxByOrNull { it.quality + if (it.locale == Locale.FRANCE) 1000 else 0 } ?: return false
        if (tts.setVoice(voice) != TextToSpeech.SUCCESS ||
            tts.setAudioAttributes(attributes) != TextToSpeech.SUCCESS) return false
        tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String) {}
            override fun onDone(id: String) { main.post { finish(id) } }
            @Deprecated("Legacy engine callback")
            override fun onError(id: String) { main.post { finish(id) } }
        })
        return true
    }

    @Suppress("DEPRECATION")
    private fun speak(text: String?): Any {
        if (!ready || text.isNullOrBlank() || text.length > 240) return false
        stop()
        val granted = if (Build.VERSION.SDK_INT >= 26) {
            audio.requestAudioFocus(focus!!)
        } else {
            audio.requestAudioFocus(listener, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
        }
        // A call can temporarily hold focus. Keep guidance enabled and let
        // Dart resolve a new instruction from a fresh fix after the call.
        if (granted != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) return "busy"
        val id = (++serial).toString()
        playing = id
        main.postDelayed({ finish(id) }, 12000)
        if (engine?.speak(text, TextToSpeech.QUEUE_FLUSH, null, id) == TextToSpeech.SUCCESS) return true
        finish(id)
        return false
    }

    @Suppress("DEPRECATION")
    private fun finish(id: String) {
        if (playing != id) return
        playing = null
        if (Build.VERSION.SDK_INT >= 26) audio.abandonAudioFocusRequest(focus!!)
        else audio.abandonAudioFocus(listener)
    }

    private fun stop() {
        engine?.stop()
        playing?.let { finish(it) }
    }

    private fun release() {
        generation++
        ready = false
        pending?.success(false)
        pending = null
        stop()
        engine?.shutdown()
        engine = null
    }

}
