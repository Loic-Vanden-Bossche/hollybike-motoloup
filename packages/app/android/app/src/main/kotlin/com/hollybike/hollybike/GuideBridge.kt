package com.hollybike.hollybike

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.content.ContextCompat
import com.hollybike.hollybike.tracking.TrackingForegroundService
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Requests are owned by one UI engine. Never persist an itinerary, a GPS
 * fix or account data in an action or in the notification's launch intent. */
internal class GuideBridge(
    private val context: Context,
    messenger: BinaryMessenger,
    private val resumed: () -> Boolean,
) {
    companion object {
        const val START = "com.hollybike.START_RIDE"
        const val OPEN = "com.hollybike.OPEN_GUIDE"
        var current: GuideBridge? = null
            private set
    }

    private val channel = MethodChannel(messenger, "com.hollybike/guide_service")
    private val notice by lazy { GuideNotification(context) }
    private data class Start(val args: Map<*, *>, val result: MethodChannel.Result)
    private val pending = mutableMapOf<String, Start>()

    init {
        current?.dispose()
        current = this
        channel.setMethodCallHandler { call, result ->
            val args = call.arguments as? Map<*, *>
            val id = args?.get("id") as? String
            if (id.isNullOrBlank() || current !== this) {
                result.success(false)
                return@setMethodCallHandler
            }
            val service = TrackingForegroundService.current
            when (call.method) {
                "start", "localStart" -> {
                    val local = call.method == "localStart"
                    if (!resumed() || !local && !notice.enabled()) {
                        result.success("unavailable")
                        return@setMethodCallHandler
                    }
                    val intent = Intent(context, TrackingForegroundService::class.java)
                        .setAction(START).putExtra("id", id)
                    pending.put(id, Start(args, result))?.result?.success("cancelled")
                    try {
                        ContextCompat.startForegroundService(context, intent)
                    } catch (_: RuntimeException) {
                        pending.remove(id)?.result?.success("unavailable")
                    }
                }
                "update" -> result.success(service?.updateGuide(id, args) == true)
                "localUpdate" -> result.success(service?.updateLocal(id, args) == true)
                "stop", "localStop" -> {
                    pending.remove(id)?.result?.success("cancelled")
                    service?.release(id)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun attach(service: TrackingForegroundService, id: String): Boolean {
        val request = pending.remove(id) ?: return false
        val status = try {
            service.attach(id, request.args)
        } catch (_: RuntimeException) {
            service.release(id)
            "unavailable"
        }
        request.result.success(status)
        return status != "unavailable"
    }

    fun send(id: String, command: String, data: Any? = null) {
        channel.invokeMethod(command, mapOf("id" to id, "data" to data))
    }

    fun dispose() {
        if (current !== this) return
        current = null
        pending.values.forEach { it.result.success("cancelled") }
        pending.clear()
        channel.setMethodCallHandler(null)
        TrackingForegroundService.current?.releaseUi()
    }
}

/** Action intents are immutable and restricted to a single live ride. */
class GuideActions : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra("id") ?: return
        val action = intent.action ?: return
        if (action !in listOf("voice", "repeat", "end")) return
        val service = TrackingForegroundService.current ?: return
        if (id != service.guideId) return
        GuideBridge.current?.send(id, action)
        if (action == "end") service.release(id)
    }

    companion object {
        private const val FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT

        fun open(context: Context, id: String): PendingIntent = PendingIntent.getActivity(
            context, id.hashCode(),
            Intent(context, MainActivity::class.java)
                .setAction(GuideBridge.OPEN)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .putExtra("id", id),
            FLAGS,
        )

        fun command(context: Context, id: String, command: String): PendingIntent =
            PendingIntent.getBroadcast(
                context, id.hashCode(),
                Intent(context, GuideActions::class.java).setAction(command).putExtra("id", id),
                FLAGS,
            )
    }
}
