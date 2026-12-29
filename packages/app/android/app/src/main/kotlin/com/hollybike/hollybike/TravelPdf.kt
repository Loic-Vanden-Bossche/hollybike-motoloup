package com.hollybike.hollybike

import android.app.Service
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.Binder
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Parcel
import android.os.ParcelFileDescriptor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

// A group ticket is untrusted. Decode one page at a time in a process with no
// app permissions. It receives two file descriptors, never a path or an intent URL.
class TravelPdfService : Service() {
    private val renderer = object : Binder() {
        override fun onTransact(code: Int, data: Parcel, reply: Parcel?, flags: Int): Boolean {
            if (code != IBinder.FIRST_CALL_TRANSACTION || reply == null) return super.onTransact(code, data, reply, flags)
            val index = data.readInt()
            val source = ParcelFileDescriptor.CREATOR.createFromParcel(data)
            val dest = ParcelFileDescriptor.CREATOR.createFromParcel(data)
            val count = try {
                ParcelFileDescriptor.AutoCloseOutputStream(dest).use { output ->
                    PdfRenderer(source).use { pdf ->
                        pdf.openPage(index).use { page ->
                            val scale = 2000.0 / maxOf(1, page.width, page.height)
                            val image = Bitmap.createBitmap((page.width * scale).toInt().coerceIn(1, 2000),
                                (page.height * scale).toInt().coerceIn(1, 2000), Bitmap.Config.ARGB_8888)
                            try {
                                image.eraseColor(Color.WHITE)
                                page.render(image, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                check(image.compress(Bitmap.CompressFormat.PNG, 100, output))
                            } finally {
                                image.recycle()
                            }
                        }
                        pdf.pageCount
                    }
                }
            } catch (_: Exception) {
                source.close()
                0
            }
            reply.writeInt(count)
            return true
        }
    }

    override fun onBind(intent: Intent): IBinder = renderer
}

internal class TravelPdf(private val context: Context, messenger: BinaryMessenger) {
    private val work = Executors.newSingleThreadExecutor()
    private val ui = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "com.hollybike/travel_pdf")

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "page") return@setMethodCallHandler result.notImplemented()
            val bytes = call.argument<ByteArray>("bytes")
            val index = call.argument<Int>("index")
            if (bytes == null || bytes.size !in 1..3145728 || index == null || index < 0) {
                return@setMethodCallHandler result.error("invalid", "Document invalide", null)
            }
            work.execute {
                val answer = try { render(bytes, index) } catch (_: Exception) { null }
                ui.post {
                    if (!work.isShutdown) {
                        if (answer != null) result.success(answer)
                        else result.error("unreadable", "Lecture impossible", null)
                    }
                }
            }
        }
    }

    private fun render(bytes: ByteArray, index: Int): Map<String, Any> {
        val ready = CountDownLatch(1)
        var remote: IBinder? = null
        val link = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName, binder: IBinder) {
                remote = binder
                ready.countDown()
            }
            override fun onServiceDisconnected(name: ComponentName) { ready.countDown() }
        }
        check(context.bindService(Intent(context, TravelPdfService::class.java), link, Context.BIND_AUTO_CREATE))
        try {
            check(ready.await(8, TimeUnit.SECONDS))
            val input = File.createTempFile("ticket-", ".pdf", context.cacheDir)
            try {
                val output = File.createTempFile("ticket-", ".png", context.cacheDir)
                val data = Parcel.obtain()
                val reply = Parcel.obtain()
                try {
                    input.writeBytes(bytes)
                    data.writeInt(index)
                    ParcelFileDescriptor.open(input, ParcelFileDescriptor.MODE_READ_ONLY).use { it.writeToParcel(data, 0) }
                    ParcelFileDescriptor.open(output, ParcelFileDescriptor.MODE_WRITE_ONLY).use { it.writeToParcel(data, 0) }
                    check(requireNotNull(remote).transact(IBinder.FIRST_CALL_TRANSACTION, data, reply, 0))
                    val count = reply.readInt()
                    check(count > index && output.length() in 1..18000000L)
                    return mapOf("count" to count, "image" to output.readBytes())
                } finally {
                    data.recycle()
                    reply.recycle()
                    output.delete()
                }
            } finally { input.delete() }
        } finally { context.unbindService(link) }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        work.shutdownNow()
    }
}
