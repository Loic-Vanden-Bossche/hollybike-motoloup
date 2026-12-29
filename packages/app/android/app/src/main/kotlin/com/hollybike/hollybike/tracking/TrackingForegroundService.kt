package com.hollybike.hollybike.tracking

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationManager
import android.app.Service
import android.content.BroadcastReceiver
import android.content.IntentFilter
import androidx.core.content.ContextCompat
import com.hollybike.hollybike.NavigationVoice
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import com.hollybike.hollybike.auto.AutoConnection
import com.hollybike.hollybike.auto.AutoOffline
import com.hollybike.hollybike.auto.AutoRide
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
		val end = GuideActions.open(context, id, confirm = true)
	}

	// A single engine owns the GPS and journal. Only club sharing starts
	// networking. UI handoff data never enters an Intent or durable storage.
	private var lastStartId = 0
	private var engine: FlutterEngine? = null
	private var localId: String? = null
	private var recording: RecordingNotification? = null
	private var controls: GuideControls? = null
	val guideId: String? get() = controls?.id
	private var projection: AutoRide? = null
	private var offline: AutoOffline? = null
	private var simulation = false
	private var frame: Map<*, *> = emptyMap<String, Any>()
	private var notice: GuideNotification? = null
	private var sharedEvent: Int? = null
	private var sharedAccount: String? = null
	private var local: Map<*, *>? = null
	private var checkpoint = mapOf<String, Any?>()
	private var detached = false
	private var confirmExit = false
	private var dismissed = false
	private var stopping = false
	private var releaseVoice: (() -> Unit)? = null
	private val cardId = UUID.randomUUID().toString()
	private val dismiss by lazy { GuideActions.command(this, cardId, "dismiss") }
	private val screen = object : BroadcastReceiver() {
		override fun onReceive(context: Context, intent: Intent) {
			refreshPresentation()
		}
	}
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
		notificationManager.cancel("ride_pause", -444)
		ContextCompat.registerReceiver(this, screen, IntentFilter().apply {
			addAction(Intent.ACTION_USER_PRESENT)
			addAction(Intent.ACTION_SCREEN_OFF)
			addAction(Intent.ACTION_SCREEN_ON)
			addAction(Intent.ACTION_CONFIGURATION_CHANGED)
		}, ContextCompat.RECEIVER_NOT_EXPORTED)
	}

	private fun startEngine() {
		val loader = FlutterInjector.instance().flutterLoader()
		loader.startInitialization(applicationContext)
		loader.ensureInitializationComplete(applicationContext, null)

		engine = FlutterEngine(this).also { it.plugins.add(SessionStoreLock()) }

		releaseVoice = NavigationVoice.bind(this, engine!!.dartExecutor.binaryMessenger)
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
				"localFix", "localWrite", "localFailed", "localMetrics" -> {
					val data = call.arguments as? Map<*, *>
					val id = localId
					if (id != null && data != null && data["id"] == id) {
						if (call.method == "localMetrics") record(data)
						else MainActivity.uiMessenger?.let {
							MethodChannel(it, "com.hollybike/local_recording").invokeMethod(call.method, data)
						}
						if (call.method == "localFailed") release(id)
					}
					result.success(null)
				}
				"guideFinished", "guideFrame" -> {
					val data = call.arguments as? Map<*, *>
					val id = guideId
					if (id != null && data != null && data["id"] == id) {
						if (call.method == "guideFinished") {
							GuideBridge.current?.send(id, "expired")
							release(id)
						} else if (detached) updateGuide(id, data, headless = true)
					}
					result.success(null)
				}
				"guideFix" -> {
					if (!detached) guideId?.let { GuideBridge.current?.send(it, "fix", call.arguments) }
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
		if (intent?.action == AutoConnection.START) {
			val request = AutoConnection.pending(intent.getStringExtra("id"))
			if (request == null) refreshOwners() else startProjectedGuide(request)
			return START_NOT_STICKY
		}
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
		val account = intent.getStringExtra("account")
		if (simulation || account.isNullOrBlank() || guideId != null && account != checkpoint["account"] ||
			running || stopping || localId != null || token.isBlank() || host.isBlank() || eventId <= 0) {
			refreshOwners()
			return START_NOT_STICKY
		}

		sharedAccount = account
		sharedEvent = eventId
		recording = RecordingNotification(this, eventId = eventId, onPreviewReady = ::previewReady,
			dismiss = dismiss, canPromote = { !dismissed })
		running = true
		try {
			refreshOwners()
			if (engine == null) startEngine()
		} catch (_: RuntimeException) {
			running = false
			sharedEvent = null
			clearRecording()
			refreshOwners()
			return START_NOT_STICKY
		}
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
				// GPS remains owned by this engine across recording changes.
			}
			override fun error(code: String, message: String?, details: Any?) = failed()
			override fun notImplemented() = failed()
			private fun failed() {
				if (source !== fromServiceChannel || !running || sharedEvent != eventId) return
				MainActivity.uiMessenger?.let { messenger ->
					MethodChannel(messenger, UI_BRIDGE_CHANNEL).invokeMethod("recordingFailed", null)
				}
				endTracking()
			}
		})
		return START_NOT_STICKY
	}

	private fun request(method: String, data: Any?, done: (Any?) -> Unit) {
		val source = fromServiceChannel ?: return done(null)
		var answered = false
		val timeout = Runnable {
			if (!answered) {
				answered = true
				done(null)
			}
		}
		main.postDelayed(timeout, 6000)
		source.invokeMethod(method, data, object : MethodChannel.Result {
			private fun finish(value: Any?) {
				if (answered) return
				answered = true
				main.removeCallbacks(timeout)
				done(if (source === fromServiceChannel) value else null)
			}
			override fun success(result: Any?) = finish(result ?: true)
			override fun error(code: String, message: String?, details: Any?) = finish(null)
			override fun notImplemented() = finish(null)
		})
	}

	private fun reject(result: MethodChannel.Result) {
		refreshOwners()
		result.success("unavailable")
	}

	internal fun attach(id: String, args: Map<*, *>, result: MethodChannel.Result) {
		val journal = args["local"] == true
		if (journal) {
			if (simulation || running || stopping || localId != null || args["version"] != 1 ||
				args["account"] !is String || guideId != null && args["account"] != checkpoint["account"]) return reject(result)
			pendingRequest = null
			local = args
			localId = id
			recording = RecordingNotification(this, localId = id, personal = args["personal"] == true,
				onPreviewReady = ::previewReady, dismiss = dismiss, canPromote = { !dismissed })
		} else {
			val initial = args["frame"] as? Map<*, *> ?: return reject(result)
			val transfer = args["transfer"] as? Map<*, *> ?: return reject(result)
			if (guideId != null || initial["version"] != 1 || transfer["version"] != 1 ||
				transfer["account"] !is String || transfer["plan"] !is ByteArray ||
				localId != null && transfer["account"] != local?.get("account") ||
				running && transfer["account"] != sharedAccount) return reject(result)
			controls = GuideControls(this, id)
			notice = GuideNotification(this, onPreviewReady = ::previewReady,
				dismiss = dismiss, canPromote = { !dismissed })
			frame = initial.filterKeys { it != "auto" }
			offline = AutoOffline.read(this, transfer)
			saveTransfer(transfer)
			armWatchdog()
		}
		refreshOwners()
		if (engine == null) startEngine()
		request(if (journal) "localStart" else "beginGuide", if (journal) args else id) { ok ->
			if (ok == null || id != (if (journal) localId else guideId)) {
				release(id)
				result.success("unavailable")
			} else {
				result.success(if (journal) "active" else "shared")
				if (!journal && AutoConnection.connected) projection(true)
			}
		}
	}

	// Same foreground slot and Dart matcher as a guide launched on the phone.
	private fun startProjectedGuide(request: AutoConnection.Request) {
		val data = request.transfer
		val initial = data["frame"] as? Map<*, *>
		val id = request.id
		val account = data["account"] as? String
		if (guideId != null || stopping || initial?.get("version") != 1 || data["version"] != 1 ||
			data["plan"] !is ByteArray || account.isNullOrBlank() ||
			localId != null && local?.get("account") != account || running && sharedAccount != account ||
			request.simulation && (running || localId != null) ||
			!getSystemService(NotificationManager::class.java)!!.areNotificationsEnabled()) {
			refreshOwners()
			return AutoConnection.finish(request, false)
		}
		fun fail() {
			if (guideId == id) release(id) else refreshOwners()
			AutoConnection.finish(request, false)
		}
		try {
			controls = GuideControls(this, id)
			notice = GuideNotification(this, onPreviewReady = ::previewReady,
				dismiss = dismiss, canPromote = { !dismissed })
			if (notice?.enabled() != true) return fail()
			simulation = request.simulation
			offline = AutoOffline.read(this, data)
			detached = true
			frame = initial.filterKeys { it != "auto" }
			saveTransfer(data)
			refreshOwners()
			armWatchdog()
			if (engine == null) startEngine()
			this.request(if (simulation) "simulateGuide" else "startAutoGuide", checkpoint) { ok ->
				if (guideId != id || ok == null || AutoConnection.pending(id) !== request) fail()
				else {
					AutoConnection.finish(request, true)
					projection(true)
				}
			}
		} catch (_: RuntimeException) {
			fail()
		}
	}

	internal fun projection(enabled: Boolean) {
		val id = guideId ?: return
		if (simulation && !enabled) return stopProjectedGuide(id)
		if (!enabled) {
			projection = null
			publish()
		}
		action(id, if (enabled) "autoOn" else "autoOff")
		if (enabled) AutoConnection.publish(projection ?: AutoRide(id, simulation = simulation, offline = offline))
	}

	internal fun stopProjectedGuide(id: String) {
		if (guideId != id) return
		if (!detached) GuideBridge.current?.send(id, "autoStop")
		release(id)
	}

	private fun project(id: String, data: Map<*, *>) {
		if (!AutoConnection.connected) return
		val ride = projection ?: AutoRide(id, simulation = simulation, offline = offline)
		projection = ride.update(frame, data, System.currentTimeMillis())
		AutoConnection.publish(projection)
	}

	private fun saveTransfer(data: Map<*, *>) {
		if (data["version"] != 1) return
		val next = checkpoint.toMutableMap()
		for ((key, value) in data) if (key is String && key != "frame" && key != "vectorTiles" && key != "download") next[key] = value
		next["id"] = guideId
		checkpoint = next
	}

	internal fun peekGuide(account: String): Map<String, Any?>? =
		if (detached && !simulation && checkpoint["account"] == account) mapOf("id" to guideId) else null

	internal fun peekLocal(account: String): Map<*, *>? = local?.takeIf { it["account"] == account }

	internal fun takeGuide(account: String, id: String, result: MethodChannel.Result) {
		if (peekGuide(account) == null || id != guideId) return result.success(null)
		request("takeGuide", id) { data ->
			if (data !is Map<*, *> || guideId != id) return@request result.success(null)
			saveTransfer(data)
			if (GuideBridge.current == null) {
				detached = false
				detachUi()
				return@request result.success(null)
			}
			detached = false
			armWatchdog()
			result.success(checkpoint + ("confirm" to confirmExit))
			confirmExit = false
			if (AutoConnection.connected) action(id, "autoOn")
		}
	}

	internal fun detachUi() {
		val id = guideId ?: return
		if (detached) return
		detached = true
		request("detachGuide", checkpoint) { ok ->
			if (detached && guideId == id) {
				if (ok == null) release(id)
				else if (AutoConnection.connected) action(id, "autoOn")
			}
		}
	}

	internal fun sharingWithGroup(id: String) = guideId == id && running && !stopping &&
		sharedEvent != null && sharedEvent == checkpoint["event"] && sharedAccount == checkpoint["account"]

	internal fun onlineGuide(id: String) = guideId == id && checkpoint["network"] == true && !simulation

	internal fun action(id: String, command: String) {
		if (command == "dismiss") {
			if (id == cardId) dismissed = true
			return
		}
		if (id != guideId) return
		if (detached) fromServiceChannel?.invokeMethod("guideAction", mapOf("id" to id, "command" to command))
		else GuideBridge.current?.send(id, command)
	}

	internal fun openGuide(id: String, confirm: Boolean) {
		if (id != guideId) return
		if (detached) confirmExit = confirm
		else GuideBridge.current?.send(id, if (confirm) "confirmEnd" else "map")
	}

	private fun armWatchdog() {
		main.removeCallbacks(expireGuide)
		main.postDelayed(expireGuide, 90000)
	}

	private fun guidance(simple: Boolean): Notification {
		val actions = checkNotNull(controls)
		return checkNotNull(notice).build(
			frame + ("recording" to (running || localId != null)) + ("simulation" to simulation),
			actions.open, actions.voice, actions.repeat, actions.end, recording = recording, simple = simple,
		)
	}

	internal fun updateGuide(id: String, args: Map<*, *>, headless: Boolean = false): Boolean {
		if (id != guideId || detached != headless) return false
		if ("fuel" in args || "groupFeedback" in args || "coordination" in args || "rescue" in args) {
			AutoConnection.tools(id, args)
			if ("frame" !in args && "auto" !in args && "transfer" !in args) return true
		}
		// Position-only projection updates must not wake the notification renderer.
		if ("frame" !in args && args["auto"] is Map<*, *>) {
			project(id, args["auto"] as Map<*, *>)
			if ("transfer" !in args) return true
		}
		// A progress checkpoint need not wake the notification renderer.
		if (!headless && "frame" !in args) {
			val transfer = args["transfer"] as? Map<*, *> ?: return false
			if (transfer["version"] != 1) return false
			saveTransfer(transfer)
			return true
		}
		val next = args["frame"] as? Map<*, *> ?: return false
		if (next["version"] != 1) return false
		frame = next.filterKeys { it != "auto" }
		(next["auto"] as? Map<*, *>)?.let { project(id, it) }
		(args["transfer"] as? Map<*, *>)?.let(::saveTransfer)
		if (notice?.enabled() != true) {
			release(id)
			return false
		}
		publish()
		armWatchdog()
		return true
	}

	internal fun ownsLocal(id: String): Boolean = id == localId
	internal val recordingActive: Boolean get() = !stopping && (running || localId != null)
	internal fun canStopShared() = running && !stopping && recording?.canStop() == true
	internal fun ownsShared(event: Int, id: String?): Boolean =
		running && guideId == null && sharedEvent == event && recording?.owner == id && id != null

	private fun record(args: Map<*, *>) {
		if (args["version"] != 1) return
		recording?.record(args)
		if (guideId == null) publishRecording()
	}

	private fun publishRecording() {
		if (guideId == null && recording != null) publish()
		armExpiry()
	}

	// All owners replace the same card. A failed rich renderer never shuts
	// down the GPS writer. Retry immediately with a small native notification.
	private fun publish(foreground: Boolean = false, force: Boolean = false) {
		if (current !== this || controls == null && recording == null) return
		fun post(simple: Boolean) {
			val card = if (controls != null) guidance(simple)
				else recording?.build(foreground || force || simple, simple = simple) ?: return
			if (foreground) startForeground(NOTIF_ID, card)
			else notificationManager.notify(NOTIF_ID, card)
		}
		try {
			post(false)
		} catch (_: RuntimeException) {
			try {
				post(true)
			} catch (error: RuntimeException) {
				if (foreground) throw error
			}
		}
	}

	private fun previewReady() = publish(force = true)

	internal fun refreshPresentation() {
		publish(force = true)
		armExpiry()
	}

	private fun armExpiry() {
		main.removeCallbacks(expireFix)
		if (guideId != null) return
		val remaining = recording?.freshFor ?: return
		if (remaining > 0) main.postDelayed(expireFix, remaining)
	}

	private fun refreshOwners() {
		armExpiry()
		if (guideId != null || recording != null) {
			publish(foreground = true)
		} else if (!stopping && lastStartId != 0) {
			stopSelfResult(lastStartId)
		}
	}

	private fun clearRecording() {
		recording?.close()
		recording = null
		local = null
		localId = null
		sharedAccount = null
		sharedEvent = null
	}

	internal fun release(id: String, done: (Boolean) -> Unit = {}) {
		when (id) {
			guideId -> {
				controls = null
				projection = null
				offline = null
				simulation = false
				AutoConnection.publish(null)
				notice?.close()
				notice = null
				checkpoint = emptyMap()
				frame = emptyMap<String, Any>()
				detached = false
				confirmExit = false
				main.removeCallbacks(expireGuide)
				fromServiceChannel?.invokeMethod("stopGuide", id)
				NavigationVoice.endGuide()
				refreshOwners()
				done(true)
			}
			localId -> finishRecording("localStop", id, done)
			else -> done(false)
		}
	}

	private fun endTracking(done: (Boolean) -> Unit = {}) {
		if (!running) return done(!stopping)
		finishRecording("stopShared", null, done)
	}

	private fun finishRecording(method: String, id: String?, done: (Boolean) -> Unit) {
		if (stopping) return done(false)
		stopping = true
		request(method, id) { saved ->
			running = false
			stopping = false
			clearRecording()
			refreshOwners()
			done(saved == true)
		}
	}

	private fun stopEngine(done: (Boolean) -> Unit = {}) {
		running = false
		clearRecording()
		val old = engine ?: return done(true)
		val source = fromServiceChannel
		val detachAudio = releaseVoice
		releaseVoice = null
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
				detachAudio?.invoke()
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
		unregisterReceiver(screen)
		if (current === this) {
			current = null
			if (guideId != null) AutoConnection.publish(null)
		}
		notice?.close()
		if (guideId != null) NavigationVoice.endGuide()
		main.removeCallbacks(expireGuide)
		main.removeCallbacks(expireFix)
		guideId?.let { GuideBridge.current?.send(it, "expired") }
		stopEngine()
		super.onDestroy()
	}

	override fun onBind(intent: Intent?): IBinder? = null
}
