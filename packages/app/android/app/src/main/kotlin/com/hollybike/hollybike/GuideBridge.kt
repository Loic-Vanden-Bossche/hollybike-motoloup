package com.hollybike.hollybike

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.content.ContextCompat
import com.hollybike.hollybike.tracking.TrackingForegroundService
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Pending requests belong to the requesting engine. Never persist an itinerary, a GPS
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
            val service = TrackingForegroundService.current
            val account = args?.get("account") as? String
            if (current === this && !account.isNullOrEmpty()) {
                when (call.method) {
                    "peekGuide" -> {
                        result.success(service?.peekGuide(account))
                        return@setMethodCallHandler
                    }
                    "peekLocal" -> {
                        result.success(service?.peekLocal(account))
                        return@setMethodCallHandler
                    }
                    "takeGuide" -> {
                        if (service != null && id != null) service.takeGuide(account, id, result)
                        else result.success(null)
                        return@setMethodCallHandler
                    }
                    "localJoin" -> {
                        val owner = service?.peekLocal(account)
                        result.success(if (owner != null && owner["id"] == id &&
                            owner["journal"] == args["journal"]) "active" else "unavailable")
                        return@setMethodCallHandler
                    }
                }
            }
            if (id.isNullOrBlank() || current !== this) {
                result.success(false)
                return@setMethodCallHandler
            }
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
                "stop", "localStop" -> {
                    pending.remove(id)?.result?.success("cancelled")
                    if (service == null) result.success(false)
                    else service.release(id) { result.success(it) }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun attach(service: TrackingForegroundService, id: String): Boolean {
        val request = pending.remove(id) ?: return false
        val status = try {
            service.attach(id, request.args, request.result)
            return true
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
        TrackingForegroundService.current?.detachUi()
    }
}

/** Action intents are immutable and restricted to a single live ride. */
class GuideActions : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra("id") ?: return
        val action = intent.action ?: return
        if (action !in listOf("voice", "repeat", "dismiss")) return
        val service = TrackingForegroundService.current ?: return
        service.action(id, action)
    }

    companion object {
        private const val FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_CANCEL_CURRENT

        fun open(context: Context, id: String, confirm: Boolean = false): PendingIntent = PendingIntent.getActivity(
            context, if (confirm) id.hashCode().inv() else id.hashCode(),
            Intent(context, MainActivity::class.java)
                .setAction(GuideBridge.OPEN)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .putExtra("id", id).putExtra("confirm", confirm),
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
