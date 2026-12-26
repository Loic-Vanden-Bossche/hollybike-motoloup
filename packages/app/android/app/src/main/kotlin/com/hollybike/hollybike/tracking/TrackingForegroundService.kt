package com.hollybike.hollybike.tracking

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import com.hollybike.hollybike.GuideActions
import com.hollybike.hollybike.GuideBridge
import com.hollybike.hollybike.GuideNotification
import com.hollybike.hollybike.MainActivity
import com.hollybike.hollybike.SessionStoreLock
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

@SuppressLint("InlinedApi")
class TrackingForegroundService : Service() {

	companion object {
		@Volatile
		var running = false
			private set

		var current: TrackingForegroundService? = null
			private set

		// The UI and service callbacks both run on the main thread. A queued
		// start is valid only until the request is cancelled or superseded.
		private const val EXTRA_REQUEST = "tracking_request"
		private var pendingRequest: String? = null

		internal fun newTrackingIntent(context: Context): Intent {
			val request = UUID.randomUUID().toString()
			pendingRequest = request
			return Intent(context, TrackingForegroundService::class.java).putExtra(EXTRA_REQUEST, request)
		}

		internal fun cancelTracking(done: (Boolean) -> Unit) {
			pendingRequest = null
			current?.endTracking(done) ?: done(true)
		}

		private const val NOTIF_ID = 444

		const val EXTRA_TOKEN = "token"
		const val EXTRA_REFRESH_TOKEN = "refreshToken"
		const val EXTRA_DEVICE_ID = "deviceId"
		const val EXTRA_HOST = "host"
		const val EXTRA_EVENT_ID = "eventId"
		const val EXTRA_TRACKING_EVENT_ID = "tracking_event_id"
		const val EXTRA_AUTO_TERMINATE = "auto_terminate"
		private const val DART_ENTRYPOINT = "locationServiceMain"
		private const val LOC_CHANNEL = "com.hollybike/location_service"
		private const val UI_BRIDGE_CHANNEL = "com.hollybike/location_bridge"
	}

	private class GuideControls(context: Context, val id: String) {
		val open = GuideActions.open(context, id)
		val voice = GuideActions.command(context, id, "voice")
		val repeat = GuideActions.command(context, id, "repeat")
		val end = GuideActions.command(context, id, "end")
	}

	// Only a shared recording needs the headless engine and credentials.
	// Guidance and a private log remain independent owners of the same FGS.
	private var lastStartId = 0
	private var engine: FlutterEngine? = null
	private var localId: String? = null
	private var recording: RecordingNotification? = null
	private var controls: GuideControls? = null
	val guideId: String? get() = controls?.id
	private var frame: Map<*, *> = emptyMap<String, Any>()
	private val guideNotification by lazy { GuideNotification(this) }
	private val main = Handler(Looper.getMainLooper())
	private val expireGuide = Runnable {
		guideId?.let {
			GuideBridge.current?.send(it, "expired")
			release(it)
		}
	}

	private var fromServiceChannel: MethodChannel? = null

	private lateinit var notificationManager: NotificationManager
	private val expireFix = Runnable { publishRecording() }

	override fun onCreate() {
		super.onCreate()
		current = this
		notificationManager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
		RecordingNotification.ensureChannel(notificationManager)
	}

	private fun startEngine() {
		val loader = FlutterInjector.instance().flutterLoader()
		loader.startInitialization(applicationContext)
		loader.ensureInitializationComplete(applicationContext, null)

		engine = FlutterEngine(this).also { it.plugins.add(SessionStoreLock()) }

		val entrypoint = DartExecutor.DartEntrypoint(loader.findAppBundlePath(), DART_ENTRYPOINT)
		engine!!.dartExecutor.executeDartEntrypoint(entrypoint)

		val source = MethodChannel(engine!!.dartExecutor.binaryMessenger, LOC_CHANNEL)
		fromServiceChannel = source
		source.setMethodCallHandler { call, result ->
			if (source !== fromServiceChannel) {
				result.success(null)
				return@setMethodCallHandler
			}
			when (call.method) {
				"guideFix" -> {
					guideId?.let { GuideBridge.current?.send(it, "fix", call.arguments) }
					result.success(null)
				}
				"position" -> {
					// Forward raw position to the UI engine if it's alive.
					val args = call.arguments
					MainActivity.uiMessenger?.let { messenger ->
						MethodChannel(messenger, UI_BRIDGE_CHANNEL).invokeMethod("position", args)
					}
					result.success(null)
				}
				"recordingFailed" -> {
					MainActivity.uiMessenger?.let { messenger ->
						MethodChannel(messenger, UI_BRIDGE_CHANNEL).invokeMethod("recordingFailed", null)
					}
					result.success(null)
					endTracking()
				}
				"updateNotification" -> {
					if (running) (call.arguments as? Map<*, *>)?.let { record(it) }
					result.success(null)
				}
				else -> result.notImplemented()
			}
		}
	}

	override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
		lastStartId = startId
		if (intent?.action == GuideBridge.START) {
			val id = intent.getStringExtra("id")
			if (id == null || GuideBridge.current?.attach(this, id) != true) refreshOwners()
			return START_NOT_STICKY
		}
		if (intent == null || pendingRequest == null || intent.getStringExtra(EXTRA_REQUEST) != pendingRequest) {
			refreshOwners()
			return START_NOT_STICKY
		}
		pendingRequest = null
		val token = intent.getStringExtra(EXTRA_TOKEN) ?: ""
		val host = intent.getStringExtra(EXTRA_HOST) ?: ""
		val eventId = intent.getIntExtra(EXTRA_EVENT_ID, 0)
		if (localId != null || token.isBlank() || host.isBlank() || eventId <= 0) {
			refreshOwners()
			return START_NOT_STICKY
		}

		recording = RecordingNotification(this, eventId = eventId)
		running = true
		refreshOwners()
		if (engine == null) startEngine()
		val source = fromServiceChannel
		source?.invokeMethod("start", mapOf(
			"guiding" to (guideId != null),
			EXTRA_TOKEN to token,
			EXTRA_HOST to host,
			EXTRA_EVENT_ID to eventId,
			EXTRA_REFRESH_TOKEN to intent.getStringExtra(EXTRA_REFRESH_TOKEN),
			EXTRA_DEVICE_ID to intent.getStringExtra(EXTRA_DEVICE_ID),
		), object : MethodChannel.Result {
			override fun success(result: Any?) {
				if (source === fromServiceChannel) guideId?.let { GuideBridge.current?.send(it, "shared") }
			}
			override fun error(code: String, message: String?, details: Any?) = failed()
			override fun notImplemented() = failed()
			private fun failed() {
				if (source !== fromServiceChannel) return
				MainActivity.uiMessenger?.let { messenger ->
					MethodChannel(messenger, UI_BRIDGE_CHANNEL).invokeMethod("recordingFailed", null)
				}
				endTracking()
			}
		})
		return START_NOT_STICKY
	}

	internal fun attach(id: String, args: Map<*, *>): String {
		if (args["local"] == true) {
			if (running || localId != null) return "unavailable"
			pendingRequest = null
			localId = id
			recording = RecordingNotification(this, localId = id, personal = args["personal"] == true)
		} else {
			if (guideId != null && id != guideId) return "unavailable"
			if (controls == null) controls = GuideControls(this, id)
			frame = args["frame"] as? Map<*, *> ?: emptyMap<String, Any>()
			armWatchdog()
		}
		refreshOwners()
		if (running && guideId == id) {
			fromServiceChannel?.invokeMethod("guidance", true)
			return "shared"
		}
		return "active"
	}

	private fun armWatchdog() {
		main.removeCallbacks(expireGuide)
		main.postDelayed(expireGuide, 90000)
	}

	private fun guidance(): Notification {
		val actions = checkNotNull(controls)
		return guideNotification.build(
			frame + ("recording" to (running || localId != null)),
			actions.open, actions.voice, actions.repeat, actions.end,
		)
	}

	internal fun updateGuide(id: String, args: Map<*, *>): Boolean {
		if (id != guideId) return false
		frame = args["frame"] as? Map<*, *> ?: return false
		return try {
			if (!guideNotification.enabled()) {
				release(id)
				return false
			}
			notificationManager.notify(NOTIF_ID, guidance())
			armWatchdog()
			true
		} catch (_: RuntimeException) {
			release(id)
			false
		}
	}

	internal fun ownsLocal(id: String): Boolean = id == localId

	internal fun updateLocal(id: String, args: Map<*, *>): Boolean {
		if (!ownsLocal(id)) return false
		record(args)
		return true
	}

	private fun record(args: Map<*, *>) {
		recording?.record(args)
		if (guideId == null) publishRecording()
	}

	private fun publishRecording() {
		val card = recording ?: return
		if (guideId != null) return
		try {
			card.build()?.let { notificationManager.notify(NOTIF_ID, it) }
		} catch (_: SecurityException) {
			// A notification permission change must not interrupt the journal.
		}
		armExpiry()
	}

	// One delayed callback only when the visible card can become stale. No
	// periodic timer, network request, wake lock or second location provider.
	private fun armExpiry() {
		main.removeCallbacks(expireFix)
		if (guideId != null) return
		val remaining = recording?.freshFor ?: return
		if (remaining > 0) main.postDelayed(expireFix, remaining)
	}

	private fun refreshOwners() {
		armExpiry()
		val notification = when {
			guideId != null -> guidance()
			recording != null -> checkNotNull(recording?.build(force = true))
			else -> {
				// A later start can already be queued for another owner.
				if (lastStartId != 0) stopSelfResult(lastStartId)
				return
			}
		}
		startForeground(NOTIF_ID, notification)
	}

	internal fun release(id: String) {
		when (id) {
			guideId -> {
				controls = null
				frame = emptyMap<String, Any>()
				main.removeCallbacks(expireGuide)
				fromServiceChannel?.invokeMethod("guidance", false)
			}
			localId -> {
				localId = null
				recording = null
			}
			else -> return
		}
		refreshOwners()
	}

	internal fun releaseUi() {
		localId?.let { release(it) }
		guideId?.let { release(it) }
	}

	private fun endTracking(done: (Boolean) -> Unit = {}) {
		if (!running) return done(true)
		stopEngine(done)
		guideId?.let { GuideBridge.current?.send(it, "standalone") }
		refreshOwners()
	}

	private fun stopEngine(done: (Boolean) -> Unit = {}) {
		running = false
		if (localId == null) recording = null
		val old = engine ?: return done(true)
		val source = fromServiceChannel
		engine = null
		fromServiceChannel = null
		source?.setMethodCallHandler(null)
		// Dart cancels the subscription and flushes the last GPS write before
		// replying. Only destroy this engine, even if a new ride has started.
		var finished = false
		fun finish(saved: Boolean) {
			if (finished) return
			finished = true
			main.post {
				old.destroy()
				done(saved)
			}
		}
		val timeout = Runnable { finish(false) }
		main.postDelayed(timeout, 6000)
		source?.invokeMethod("stop", null, object : MethodChannel.Result {
			private fun complete(saved: Boolean) {
				main.removeCallbacks(timeout)
				finish(saved)
			}
			override fun success(result: Any?) = complete(true)
			override fun error(code: String, message: String?, details: Any?) = complete(false)
			override fun notImplemented() = complete(false)
		})
	}

	override fun onDestroy() {
		if (current === this) current = null
		main.removeCallbacks(expireGuide)
		main.removeCallbacks(expireFix)
		guideId?.let { GuideBridge.current?.send(it, "expired") }
		stopEngine()
		super.onDestroy()
	}

	override fun onBind(intent: Intent?): IBinder? = null
}
