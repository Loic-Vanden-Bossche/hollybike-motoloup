package com.hollybike.hollybike.auto

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import com.hollybike.hollybike.tracking.TrackingForegroundService
import java.util.UUID

/** One primary screen and optional read-only cluster displays. No serialized route, coordinates or auth in an Intent. */
internal object AutoConnection {
    const val START = "com.hollybike.START_PROJECTED_GUIDE"
    private val handler by lazy { Handler(Looper.getMainLooper()) }
    private var screen: ((AutoRide?) -> Unit)? = null
    private var feedback: ((String, Map<*, *>) -> Unit)? = null
    private val clusters = mutableSetOf<(AutoRide?) -> Unit>()
    private var start: Request? = null

    class Request(val owner: Any, val transfer: Map<*, *>, val simulation: Boolean,
                  val done: (Boolean) -> Unit) {
        val id = UUID.randomUUID().toString()
        val timeout = Runnable { cancel(owner) }
    }

    val connected get() = screen != null || clusters.isNotEmpty()

    fun connect(listener: (AutoRide?) -> Unit, tools: (String, Map<*, *>) -> Unit) {
        feedback = tools
        screen = listener
        TrackingForegroundService.current?.projection(true)
    }

    fun disconnect(listener: (AutoRide?) -> Unit) {
        if (screen !== listener) return
        screen = null
        feedback = null
        if (!connected) TrackingForegroundService.current?.projection(false)
    }

    fun attachCluster(render: (AutoRide?) -> Unit) {
        clusters.add(render)
        TrackingForegroundService.current?.projection(true)
    }

    fun detachCluster(render: (AutoRide?) -> Unit) {
        clusters.remove(render)
        if (!connected) TrackingForegroundService.current?.projection(false)
    }

    // A disconnected projection must not bring down phone guidance.
    private inline fun dispatch(block: () -> Unit) {
        try {
            block()
        } catch (_: androidx.car.app.HostException) {
            // The phone continues even if the host went away mid-delivery.
        }
    }

    fun tools(id: String, data: Map<*, *>) {
        dispatch { feedback?.invoke(id, data) }
    }

    fun publish(ride: AutoRide?) {
        dispatch { screen?.invoke(ride) }
        clusters.toList().forEach { draw -> dispatch { draw(ride) } }
    }

    fun launch(context: Context, owner: Any, transfer: Map<*, *>, simulation: Boolean, done: (Boolean) -> Unit) {
        if (screen == null || start != null || TrackingForegroundService.current?.guideId != null) {
            return done(false)
        }
        val request = Request(owner, transfer, simulation, done)
        start = request
        handler.postDelayed(request.timeout, 15000)
        try {
            ContextCompat.startForegroundService(context, Intent(context, TrackingForegroundService::class.java)
                .setAction(START).putExtra("id", request.id))
        } catch (_: RuntimeException) {
            finish(request, false)
        }
    }

    fun pending(id: String?) = start?.takeIf { it.id == id && screen != null }

    fun finish(request: Request, ok: Boolean) {
        if (request !== start) return
        start = null
        handler.removeCallbacks(request.timeout)
        request.done(ok)
    }

    fun cancel(owner: Any) {
        val request = start?.takeIf { it.owner === owner } ?: return
        finish(request, false)
        TrackingForegroundService.current?.stopProjectedGuide(request.id)
    }
}
