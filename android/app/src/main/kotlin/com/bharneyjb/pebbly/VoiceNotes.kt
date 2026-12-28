package com.bharneyjb.pebbly

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.speech.RecognitionListener
import android.speech.RecognitionSupport
import android.speech.RecognitionSupportCallback
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.annotation.RequiresApi
import java.io.File
import java.io.IOException
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Locale
import kotlin.concurrent.thread
import kotlin.math.abs
import kotlin.math.sqrt

/**
 * Records voice notes and plays them.
 *
 * They are kept out of phone backups, which stop altogether once an app has
 * more than 25 MB to save.
 */
class VoiceNotes(context: Context, private val tell: (method: String, about: Any?) -> Unit) {
    private val main = Handler(Looper.getMainLooper())
    private val folder = File(context.noBackupFilesDir, "voice")
    private var recording: Recording? = null
    private var player: MediaPlayer? = null

    fun file(name: String) = File(folder, "$name.wav")

    @SuppressLint("MissingPermission") // The app asks before it starts.
    fun start(name: String): Boolean {
        stop()
        folder.mkdirs()
        val size = AudioRecord.getMinBufferSize(RATE, CHANNEL, ENCODING)
        if (size <= 0) return false
        val microphone = try {
            AudioRecord(MediaRecorder.AudioSource.MIC, RATE, CHANNEL, ENCODING, maxOf(size, RATE))
        } catch (_: SecurityException) {
            return false
        }
        if (microphone.state != AudioRecord.STATE_INITIALIZED) {
            microphone.release()
            return false
        }
        microphone.startRecording()
        if (microphone.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
            microphone.release()
            return false
        }
        recording = Recording(microphone, file(name))
        return true
    }

    /** How many seconds long it is, or null if there's too little to keep. */
    fun stop(): Double? {
        val finished = recording ?: return null
        recording = null
        val seconds = finished.finish()
        return seconds.takeIf { it >= 0.5 }
    }

    fun play(name: String): Boolean {
        stopPlaying()
        return try {
            player = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build(),
                )
                setDataSource(file(name).path)
                setOnCompletionListener {
                    stopPlaying()
                    tell("played", null)
                }
                prepare()
                start()
            }
            true
        } catch (_: IOException) {
            stopPlaying()
            false
        }
    }

    fun stopPlaying() {
        player?.release()
        player = null
    }

    fun keep(names: List<String>) {
        val wanted = names.map { file(it).name }.toSet()
        val now = recording?.file
        folder.listFiles()?.filter { it.name !in wanted && it != now }?.forEach { it.delete() }
    }

    fun close() {
        stop()
        stopPlaying()
    }

    /** Copies the microphone into a file until it's told to finish. */
    private inner class Recording(private val microphone: AudioRecord, val file: File) {
        @Volatile private var going = true
        private var bytes = 0L

        private val copying = thread {
            RandomAccessFile(file, "rw").use { out ->
                out.setLength(0)
                out.write(Wav.header(0))
                val chunk = ByteArray(RATE / 5) // A tenth of a second.
                while (going) {
                    val read = microphone.read(chunk, 0, chunk.size)
                    if (read < 0) {
                        main.post { if (recording === this@Recording) tell("cutOff", null) }
                        break
                    }
                    out.write(chunk, 0, read)
                    bytes += read
                    val level = Wav.loudness(chunk, read)
                    main.post { if (going) tell("level", level) }
                }
                out.seek(0)
                out.write(Wav.header(bytes))
            }
        }

        fun finish(): Double {
            going = false
            copying.join()
            microphone.stop()
            microphone.release()
            return bytes / (RATE * 2.0)
        }
    }

    companion object {
        /** What speech recognition works best with. */
        const val RATE = 16_000
        const val ENCODING = AudioFormat.ENCODING_PCM_16BIT
        private const val CHANNEL = AudioFormat.CHANNEL_IN_MONO
    }
}

/** A WAV file is this header, and then the sound as it came from the microphone. */
object Wav {
    const val HEADER = 44

    fun header(bytes: Long): ByteArray = ByteBuffer.allocate(HEADER)
        .order(ByteOrder.LITTLE_ENDIAN)
        .put("RIFF".toByteArray())
        .putInt((bytes + HEADER - 8).toInt())
        .put("WAVEfmt ".toByteArray())
        .putInt(16)
        .putShort(1) // Not compressed.
        .putShort(1) // One channel.
        .putInt(VoiceNotes.RATE)
        .putInt(VoiceNotes.RATE * 2)
        .putShort(2)
        .putShort(16)
        .put("data".toByteArray())
        .putInt(bytes.toInt())
        .array()

    /** From 0 to 1, evened out so that quiet speech still shows. */
    fun loudness(sound: ByteArray, length: Int): Double {
        val samples = ByteBuffer.wrap(sound, 0, length).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        var peak = 0
        while (samples.hasRemaining()) peak = maxOf(peak, abs(samples.get().toInt()))
        return sqrt(peak / 32768.0).coerceIn(0.0, 1.0)
    }
}

/** Has the phone's own speech recognition write down a voice note. */
class Transcriber(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())

    /** Gives [done] the words, or null and the reason there are none. */
    fun transcribe(file: File, done: (words: String?, problem: String?) -> Unit) {
        // Older versions of Android only listen to the microphone.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return done(null, "unsupported")
        val onDevice = SpeechRecognizer.isOnDeviceRecognitionAvailable(context)
        if (!onDevice && !SpeechRecognizer.isRecognitionAvailable(context)) {
            return done(null, "unsupported")
        }
        val recognizer = if (onDevice) {
            SpeechRecognizer.createOnDeviceSpeechRecognizer(context)
        } else {
            SpeechRecognizer.createSpeechRecognizer(context)
        }
        var answered = false
        val finish = { words: String?, problem: String? ->
            if (!answered) {
                answered = true
                // It's still inside its own callback.
                main.post { recognizer.destroy() }
                done(words, problem)
            }
        }
        if (!onDevice) {
            listen(recognizer, file, Locale.getDefault().toLanguageTag(), finish)
            return
        }
        val phone = Locale.getDefault()
        recognizer.checkRecognitionSupport(
            intent(phone.toLanguageTag()),
            context.mainExecutor,
            object : RecognitionSupportCallback {
                override fun onSupportResult(support: RecognitionSupport) {
                    val ready = closest(phone, support.installedOnDeviceLanguages)
                    val possible = closest(phone, support.supportedOnDeviceLanguages)
                        ?: closest(phone, support.pendingOnDeviceLanguages)
                    when {
                        ready != null -> listen(recognizer, file, ready, finish)
                        possible != null -> {
                            recognizer.triggerModelDownload(intent(possible))
                            finish(null, "language")
                        }
                        else -> finish(null, "unsupported")
                    }
                }

                // Some phones don't know, so find out by trying.
                override fun onError(error: Int) =
                    listen(recognizer, file, phone.toLanguageTag(), finish)
            },
        )
    }

    private fun intent(language: String) = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
        .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
        .putExtra(RecognizerIntent.EXTRA_LANGUAGE, language)
        .putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)

    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    private fun listen(
        recognizer: SpeechRecognizer,
        file: File,
        language: String,
        finish: (String?, String?) -> Unit,
    ) {
        val (reading, writing) = ParcelFileDescriptor.createPipe()
        thread {
            try {
                ParcelFileDescriptor.AutoCloseOutputStream(writing).use { out ->
                    file.inputStream().use {
                        it.skip(Wav.HEADER.toLong())
                        it.copyTo(out)
                    }
                }
            } catch (_: IOException) {
                // It stopped listening before the end.
            }
        }
        val words = mutableListOf<String>()
        fun add(results: Bundle?) {
            results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                ?.firstOrNull()?.trim()?.takeIf(String::isNotEmpty)?.let(words::add)
        }
        val end = { problem: String? ->
            reading.close()
            // Half a note is better than none.
            if (problem == null || words.isNotEmpty()) {
                finish(words.joinToString(" "), null)
            } else {
                finish(null, problem)
            }
        }
        recognizer.setRecognitionListener(object : RecognitionListener {
            override fun onSegmentResults(results: Bundle) = add(results)
            override fun onEndOfSegmentedSession() = end(null)
            override fun onResults(results: Bundle?) {
                add(results)
                end(null)
            }

            override fun onError(error: Int) = end(
                when (error) {
                    SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> null
                    SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT,
                    SpeechRecognizer.ERROR_SERVER, SpeechRecognizer.ERROR_SERVER_DISCONNECTED,
                    -> "network"
                    SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "language"
                    SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED -> "unsupported"
                    else -> "failed"
                },
            )

            override fun onReadyForSpeech(params: Bundle?) = Unit
            override fun onBeginningOfSpeech() = Unit
            override fun onRmsChanged(rmsdB: Float) = Unit
            override fun onBufferReceived(buffer: ByteArray?) = Unit
            override fun onEndOfSpeech() = Unit
            override fun onPartialResults(partialResults: Bundle?) = Unit
            override fun onEvent(eventType: Int, params: Bundle?) = Unit
        })
        recognizer.startListening(
            intent(language)
                .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, reading)
                .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
                .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, VoiceNotes.ENCODING)
                .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, VoiceNotes.RATE)
                // Go on until the recording ends, not until the first pause.
                .putExtra(
                    RecognizerIntent.EXTRA_SEGMENTED_SESSION,
                    RecognizerIntent.EXTRA_AUDIO_SOURCE,
                )
                .putExtra(
                    RecognizerIntent.EXTRA_ENABLE_FORMATTING,
                    RecognizerIntent.FORMATTING_OPTIMIZE_QUALITY,
                ),
        )
    }

    companion object {
        /**
         * The language to use out of [available]: the phone's own, or the same
         * one from elsewhere. English from most of the world is closer to
         * British English than to American.
         */
        fun closest(phone: Locale, available: List<String>): String? {
            val same = available.filter { Locale.forLanguageTag(it).language == phone.language }
            return same.firstOrNull { Locale.forLanguageTag(it).country == phone.country }
                ?: same.firstOrNull { Locale.forLanguageTag(it).country == "GB" }
                ?: same.firstOrNull()
        }
    }
}
