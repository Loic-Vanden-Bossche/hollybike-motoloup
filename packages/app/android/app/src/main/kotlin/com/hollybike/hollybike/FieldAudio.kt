package com.hollybike.hollybike

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Foreground only. Neither paths nor location metadata cross the channel. */
internal class FieldAudio(private val activity: Activity, messenger: BinaryMessenger) {
    private var recorder: MediaRecorder? = null
    private var player: MediaPlayer? = null
    private val cache = FieldMemoCache(activity.cacheDir)

    init {
        MethodChannel(messenger, "com.hollybike/field_audio").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "record" -> {
                        clear()
                        check(activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED)
                        check(activity.hasWindowFocus())
                        val target = cache.open()
                        @Suppress("DEPRECATION")
                        val mic = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) MediaRecorder(activity) else MediaRecorder()
                        recorder = mic
                        mic.apply {
                            setAudioSource(MediaRecorder.AudioSource.MIC)
                            setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                            setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                            setAudioChannels(1)
                            setAudioSamplingRate(44100)
                            setAudioEncodingBitRate(64000)
                            setMaxDuration(65000)
                            setOutputFile(target.absolutePath)
                            prepare()
                            start()
                        }
                        result.success(null)
                    }
                    "finish" -> {
                        checkNotNull(recorder).stop()
                        val target = checkNotNull(cache.current)
                        check(target.length() in 1..2097152L)
                        val bytes = target.readBytes()
                        clear()
                        result.success(bytes)
                    }
                    "play" -> {
                        clear()
                        val bytes = call.arguments as ByteArray
                        require(bytes.size in 1..2097152)
                        val source = cache.open()
                        source.writeBytes(bytes)
                        val audio = MediaPlayer()
                        player = audio
                        audio.setOnPreparedListener { if (it === player) it.start() }
                        audio.setOnCompletionListener { if (it === player) clear() }
                        audio.setOnErrorListener { media, _, _ ->
                            if (media === player) clear()
                            true
                        }
                        audio.setDataSource(source.absolutePath)
                        audio.prepareAsync()
                        result.success(null)
                    }
                    "clear" -> {
                        clear()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                clear()
                result.error("unavailable", "Mémo vocal indisponible.", null)
            }
        }
    }

    private fun release(action: () -> Unit) {
        try {
            action()
        } catch (_: RuntimeException) {
            // The media service may already have stopped. Still clear the temporary file.
        }
    }

    fun clear() {
        val audio = player
        val mic = recorder
        player = null
        recorder = null
        release { audio?.release() }
        release { mic?.release() }
        cache.clear()
    }
}

/** Only uncommitted recordings and temporary playback copies live here. */
internal class FieldMemoCache(root: File) {
    private val folder = File(root, "field-memos")
    var current: File? = null
        private set

    init {
        // Process death can skip onPause. Discard these leftovers on the next launch.
        folder.listFiles()?.filter { it.isFile && it.name.startsWith("memo-") && it.extension == "m4a" }
            ?.forEach { it.delete() }
    }

    fun open(): File {
        clear()
        check(folder.isDirectory || folder.mkdirs())
        return File.createTempFile("memo-", ".m4a", folder).also { current = it }
    }

    fun clear() {
        current?.delete()
        current = null
    }
}
