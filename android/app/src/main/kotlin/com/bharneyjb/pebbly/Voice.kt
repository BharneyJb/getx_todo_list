package com.bharneyjb.pebbly

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener

/** Reads text aloud with the phone's own voice, and says which part it has got to. */
class Voice(
    private val context: Context,
    private val tell: (method: String, about: Map<String, Int>) -> Unit,
) {
    private val main = Handler(Looper.getMainLooper())
    private val audio = context.getSystemService(AudioManager::class.java)
    private val sound = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()

    /** Null until something is first read, because starting it takes a moment. */
    private var engine: TextToSpeech? = null
    private var focus: AudioFocusRequest? = null
    private var run = 0
    private var last = 0

    fun speak(parts: List<String>, run: Int, speed: Float, started: (Boolean) -> Unit) {
        this.run = run
        last = parts.lastIndex
        withEngine { engine ->
            // Someone may have paused it while it was starting.
            if (engine == null || this.run != run) {
                started(engine != null)
                return@withEngine
            }
            takeFocus()
            engine.setSpeechRate(speed)
            val limit = TextToSpeech.getMaxSpeechInputLength()
            val queued = parts.withIndex().all { (i, part) ->
                engine.speak(
                    part.take(limit - 1),
                    if (i == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD,
                    null,
                    "$run:$i",
                ) == TextToSpeech.SUCCESS
            }
            started(queued)
        }
    }

    fun stop() {
        run = 0
        engine?.stop()
        leaveFocus()
    }

    fun close() {
        stop()
        engine?.shutdown()
        engine = null
    }

    private fun withEngine(use: (TextToSpeech?) -> Unit) {
        engine?.let { return use(it) }
        var starting: TextToSpeech? = null
        starting = TextToSpeech(context.applicationContext) { status ->
            // It can answer before the line above has finished.
            main.post {
                val ready = starting.takeIf { status == TextToSpeech.SUCCESS }
                if (ready == null) starting?.shutdown()
                ready?.setAudioAttributes(sound)
                ready?.setOnUtteranceProgressListener(progress)
                engine?.shutdown()
                engine = ready
                use(ready)
            }
        }
    }

    private val progress = object : UtteranceProgressListener() {
        override fun onStart(id: String) = at(id) { part ->
            tell("speaking", mapOf("run" to run, "part" to part))
        }

        override fun onDone(id: String) = at(id) { if (it == last) finish() }

        @Deprecated("Deprecated in Java")
        override fun onError(id: String) = at(id) { if (it == last) finish() }
    }

    /** Ignores news about anything read earlier. */
    private fun at(id: String, use: (part: Int) -> Unit) {
        val (of, part) = id.split(":").map(String::toInt)
        main.post { if (of == run) use(part) }
    }

    private fun finish() {
        val finished = run
        run = 0
        leaveFocus()
        tell("spoken", mapOf("run" to finished))
    }

    /** Quietens music while reading, and stops for a call or another app. */
    private fun takeFocus() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || focus != null) return
        focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            .setAudioAttributes(sound)
            .setOnAudioFocusChangeListener({ change ->
                val lost = change == AudioManager.AUDIOFOCUS_LOSS ||
                    change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT
                if (lost && run != 0) {
                    engine?.stop()
                    val stopped = run
                    run = 0
                    leaveFocus()
                    tell("stopped", mapOf("run" to stopped))
                }
            }, main)
            .build()
            .also(audio::requestAudioFocus)
    }

    private fun leaveFocus() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        focus?.let(audio::abandonAudioFocusRequest)
        focus = null
    }
}
