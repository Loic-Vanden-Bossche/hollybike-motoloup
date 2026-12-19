package com.hollybike.hollybike

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLExt
import android.opengl.GLES20
import android.os.SystemClock
import android.view.Surface
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors

/** EGL contexts are thread-affine. One worker owns the entire cut, with at
 * most one RGBA frame in flight. Nothing ever writes into the public gallery. */
internal class FilmEncoder(private val directory: File) {
    private val worker = Executors.newSingleThreadExecutor()
    private var movie: Movie? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "com.hollybike/film").setMethodCallHandler { call, result ->
            worker.execute {
                try {
                    when (call.method) {
                        "start" -> {
                            movie?.close()
                            val tmp = File(directory, "ride-film.mp4")
                            movie = Movie(tmp)
                            movie!!.start()
                            result.success(null)
                        }
                        "frame" -> {
                            movie!!.frame(call.arguments as ByteArray)
                            result.success(null)
                        }
                        "finish" -> {
                            movie!!.finish()
                            result.success(movie!!.file.absolutePath)
                        }
                        "close" -> {
                            movie?.close()
                            movie = null
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    movie?.close()
                    movie = null
                    result.error("film_encode", "Encodage vidéo indisponible", null)
                }
            }
        }
    }

    fun dispose() {
        worker.execute { movie?.close() }
        worker.shutdown()
    }
}

private const val WIDTH = 720
private const val HEIGHT = 1280
private const val FPS = 24
private const val RECORDABLE_ANDROID = 0x3142

private class Movie(val file: File) {
    private var codec: MediaCodec? = null
    private var muxer: MediaMuxer? = null
    private var track = -1
    private var frame = 0
    private val info = MediaCodec.BufferInfo()
    private var surface: Surface? = null
    private var display = EGL14.EGL_NO_DISPLAY
    private var context = EGL14.EGL_NO_CONTEXT
    private var window = EGL14.EGL_NO_SURFACE
    private val pixels = ByteBuffer.allocateDirect(WIDTH * HEIGHT * 4)
    private val quad = ByteBuffer.allocateDirect(32).order(ByteOrder.nativeOrder()).asFloatBuffer().apply {
        put(floatArrayOf(-1f,-1f, 1f,-1f, -1f,1f, 1f,1f))
        position(0)
    }

    fun start() {
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, WIDTH, HEIGHT).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
            setInteger(MediaFormat.KEY_BIT_RATE, 4_500_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, FPS)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        }
        file.delete()
        muxer = MediaMuxer(file.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        val encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        codec = encoder
        encoder.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        surface = encoder.createInputSurface()
        encoder.start()

        display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        check(EGL14.eglInitialize(display, null, 0, null, 0))
        val configs = arrayOfNulls<EGLConfig>(1)
        val attributes = intArrayOf(
            EGL14.EGL_RED_SIZE,8, EGL14.EGL_GREEN_SIZE,8, EGL14.EGL_BLUE_SIZE,8,
            EGL14.EGL_SURFACE_TYPE,EGL14.EGL_WINDOW_BIT,
            EGL14.EGL_RENDERABLE_TYPE,EGL14.EGL_OPENGL_ES2_BIT, RECORDABLE_ANDROID,1, EGL14.EGL_NONE
        )
        check(EGL14.eglChooseConfig(display, attributes, 0, configs, 0, 1, IntArray(1), 0))
        context = EGL14.eglCreateContext(display, configs[0]!!, EGL14.EGL_NO_CONTEXT,
            intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION,2,EGL14.EGL_NONE), 0)
        window = EGL14.eglCreateWindowSurface(display, configs[0], surface, intArrayOf(EGL14.EGL_NONE), 0)
        check(EGL14.eglMakeCurrent(display, window, window, context))

        val program = GLES20.glCreateProgram()
        fun attach(type: Int, code: String) {
            val shader = GLES20.glCreateShader(type)
            GLES20.glShaderSource(shader, code)
            GLES20.glCompileShader(shader)
            GLES20.glAttachShader(program, shader)
            GLES20.glDeleteShader(shader)
        }
        attach(GLES20.GL_VERTEX_SHADER, """
            attribute vec2 pos;
            varying vec2 uv;
            void main() {
                uv = vec2(pos.x, -pos.y) * 0.5 + 0.5;
                gl_Position = vec4(pos, 0.0, 1.0);
            }
        """)
        attach(GLES20.GL_FRAGMENT_SHADER, """
            precision mediump float;
            varying vec2 uv;
            uniform sampler2D frame;
            void main() { gl_FragColor = texture2D(frame, uv); }
        """)
        GLES20.glLinkProgram(program)
        GLES20.glUseProgram(program)
        val location = GLES20.glGetAttribLocation(program, "pos")
        GLES20.glEnableVertexAttribArray(location)
        GLES20.glVertexAttribPointer(location, 2, GLES20.GL_FLOAT, false, 0, quad)
        val textures = IntArray(1)
        GLES20.glGenTextures(1, textures, 0)
        val target = GLES20.GL_TEXTURE_2D
        GLES20.glBindTexture(target, textures[0])
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexImage2D(target, 0, GLES20.GL_RGBA, WIDTH, HEIGHT, 0, GLES20.GL_RGBA, GLES20.GL_UNSIGNED_BYTE, null)
        GLES20.glViewport(0, 0, WIDTH, HEIGHT)
        check(GLES20.glGetError() == GLES20.GL_NO_ERROR)
    }

    fun frame(bytes: ByteArray) {
        require(bytes.size == pixels.capacity() && frame < 60 * FPS)
        drain(false)
        pixels.clear()
        pixels.put(bytes)
        pixels.flip()
        GLES20.glTexSubImage2D(GLES20.GL_TEXTURE_2D, 0, 0, 0, WIDTH, HEIGHT,
            GLES20.GL_RGBA, GLES20.GL_UNSIGNED_BYTE, pixels)
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        check(GLES20.glGetError() == GLES20.GL_NO_ERROR)
        check(EGLExt.eglPresentationTimeANDROID(display, window, frame * 1_000_000_000L / FPS))
        check(EGL14.eglSwapBuffers(display, window))
        frame++
    }

    private fun drain(final: Boolean) {
        val encoder = codec!!
        val deadline = SystemClock.elapsedRealtime() + 10_000
        while (SystemClock.elapsedRealtime() < deadline) {
            when (val i = encoder.dequeueOutputBuffer(info, if (final) 10_000L else 0L)) {
                MediaCodec.INFO_TRY_AGAIN_LATER -> if (!final) return
                MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                    track = muxer!!.addTrack(encoder.outputFormat)
                    muxer!!.start()
                }
                else -> if (i >= 0) {
                    if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                        muxer!!.writeSampleData(track, encoder.getOutputBuffer(i)!!, info)
                    }
                    encoder.releaseOutputBuffer(i, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                }
            }
        }
        error("Video encoder stalled")
    }

    fun finish() {
        codec!!.signalEndOfInputStream()
        drain(true)
        muxer!!.stop()
        release()
        check(file.length() > 0)
    }

    private fun release() {
        if (display != EGL14.EGL_NO_DISPLAY) {
            EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
            EGL14.eglDestroySurface(display, window)
            EGL14.eglDestroyContext(display, context)
            EGL14.eglReleaseThread()
            EGL14.eglTerminate(display)
            display = EGL14.EGL_NO_DISPLAY
        }
        surface?.release()
        surface = null
        try { codec?.release() } catch (_: IllegalStateException) { /* Already stopped */ }
        codec = null
        try { muxer?.release() } catch (_: IllegalStateException) { /* Incomplete file */ }
        muxer = null
    }

    fun close() {
        release()
        file.delete()
    }
}
