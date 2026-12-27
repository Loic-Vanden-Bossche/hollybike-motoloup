package com.hollybike.hollybike.auto

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.hollybike.hollybike.SessionStoreLock
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/** Short-lived, UI-less reader of the phone's authenticated roadbook and offline files.
 * Only one operation may own it. Teardown invalidates pending replies before destroying Dart. */
internal class AutoPlanner(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var send: (() -> Unit)? = null
    private var generation = 0
    private val idle = Runnable { close() }

    fun call(method: String, args: Map<String, Any> = emptyMap(), result: (Any?, String?) -> Unit) {
        main.removeCallbacksAndMessages(null)
        val token = ++generation
        fun reply(value: Any?, error: String?) {
            if (token != generation) return
            ++generation
            main.removeCallbacksAndMessages(null)
            if (error == "timeout") close() else main.postDelayed(idle, 15000)
            result(value, error)
        }
        main.postDelayed({ reply(null, "timeout") }, if (method == "plan") 35000 else 15000)
        fun request(channel: MethodChannel) {
            channel.invokeMethod(method, args, object : MethodChannel.Result {
                override fun success(value: Any?) = reply(value, null)
                override fun error(code: String, message: String?, details: Any?) = reply(null, code)
                override fun notImplemented() = reply(null, "unavailable")
            })
        }
        channel?.let { request(it); return }
        send = { if (token == generation) channel?.let { request(it) } }
        if (engine != null) return
        try {
            val app = context.applicationContext
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(app)
            loader.ensureInitializationComplete(app, null)
            val worker = FlutterEngine(app)
            engine = worker
            worker.plugins.add(SessionStoreLock())
            val bridge = MethodChannel(worker.dartExecutor.binaryMessenger, "com.hollybike/auto_planner")
            bridge.setMethodCallHandler { call, feedback ->
                if (call.method != "ready" || engine !== worker || channel != null) {
                    feedback.notImplemented()
                    return@setMethodCallHandler
                }
                channel = bridge
                feedback.success(null)
                send.also { send = null }?.invoke()
            }
            worker.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "autoPlannerMain"))
        } catch (_: RuntimeException) {
            close()
            result(null, "unavailable")
        }
    }

    fun close() {
        ++generation
        main.removeCallbacksAndMessages(null)
        send = null
        channel?.setMethodCallHandler(null)
        channel = null
        val worker = engine
        engine = null
        if (worker != null) main.post { worker.destroy() }
    }
}
