package com.hollybike.hollybike.tracking

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import com.hollybike.hollybike.GuideActions
import com.hollybike.hollybike.GuideBridge
import com.hollybike.hollybike.GuideNotification
import com.hollybike.hollybike.MainActivity
import com.hollybike.hollybike.SessionStoreLock
import com.hollybike.hollybike.R
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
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

		internal fun cancelTracking() {
			pendingRequest = null
			current?.endTracking()
		}

		private const val CHANNEL_ID = "tracking_channel"
		private const val NOTIF_ID = 444
		private const val NOTIF_REQ_OPEN = 444
		private const val NOTIF_REQ_TERMINATE = 445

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
	private var personal = false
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

	// Stored so updateNotification() can mutate and re-post without rebuilding from scratch.
	private lateinit var notificationManager: NotificationManager
	private lateinit var notificationBuilder: NotificationCompat.Builder

	override fun onCreate() {
		super.onCreate()
		current = this
		ensureChannel()

		// Use the string-key overload (API 1+) instead of the typed overload (API 23+).
		notificationManager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager

		notificationBuilder = NotificationCompat.Builder(this, CHANNEL_ID)
			.setSmallIcon(R.drawable.ic_stat_hollybike)
			.setContentTitle("HollyBike")
			.setContentText("Localisation en arrière-plan active")
			// setOngoing(true) prevents the user from swiping the notification away.
			// Note: on Android 14+ the OS may still allow a temporary dismiss via
			// long-press — this is system policy and cannot be overridden by apps.
			.setOngoing(true)
			.setPriority(NotificationCompat.PRIORITY_LOW)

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
					val args = call.arguments as? Map<*, *>
					val speed = (args?.get("speed") as? Double) ?: 0.0
					val distance = (args?.get("distance") as? Double) ?: 0.0
					updateNotification(speed, distance)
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

		// Tap on notification body → open event details.
		// Use addFlags() instead of assigning the flags property to avoid
		// shadowing the 'flags: Int' parameter of onStartCommand.
		val openIntent = Intent(this, MainActivity::class.java)
			.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
			.putExtra(EXTRA_TRACKING_EVENT_ID, eventId)

		val openPendingIntent = PendingIntent.getActivity(
			this, NOTIF_REQ_OPEN, openIntent,
			PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
		)

		// "Terminer" action button → open event details and trigger the
		// terminate-journey confirmation dialog.
		val terminateIntent = Intent(this, MainActivity::class.java)
			.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
			.putExtra(EXTRA_TRACKING_EVENT_ID, eventId)
			.putExtra(EXTRA_AUTO_TERMINATE, true)

		val terminatePendingIntent = PendingIntent.getActivity(
			this, NOTIF_REQ_TERMINATE, terminateIntent,
			PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
		)

		notificationBuilder
			.setContentIntent(openPendingIntent)
			.clearActions()
			.addAction(0, "Terminer mon trajet", terminatePendingIntent)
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
			personal = args["personal"] == true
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

	private fun localRecording(): Notification {
		val open = Intent(this, MainActivity::class.java)
			.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
		return NotificationCompat.Builder(this, CHANNEL_ID)
			.setSmallIcon(R.drawable.ic_stat_hollybike)
			.setContentTitle(if (personal) "HollyBike · Balade personnelle" else "HollyBike · GPS hors connexion")
			.setContentText("Enregistrement sur cet appareil. Ouvrez la balade pour terminer.")
			.setContentIntent(PendingIntent.getActivity(this, 446, open, PendingIntent.FLAG_IMMUTABLE))
			.setOnlyAlertOnce(true).setOngoing(true).setShowWhen(false)
			.setPriority(NotificationCompat.PRIORITY_LOW)
			.build()
	}

	private fun refreshOwners() {
		val notification = when {
			guideId != null -> guidance()
			running -> notificationBuilder.build()
			localId != null -> localRecording()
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
			localId -> localId = null
			else -> return
		}
		refreshOwners()
	}

	internal fun releaseUi() {
		localId?.let { release(it) }
		guideId?.let { release(it) }
	}

	private fun endTracking() {
		if (!running) return
		stopEngine()
		guideId?.let { GuideBridge.current?.send(it, "standalone") }
		refreshOwners()
	}

	private fun stopEngine() {
		running = false
		val old = engine ?: return
		val source = fromServiceChannel
		engine = null
		fromServiceChannel = null
		source?.setMethodCallHandler(null)
		source?.invokeMethod("stop", null)
		// Let the previous journal flush without affecting a new recording.
		main.postDelayed({ old.destroy() }, 1200)
	}

	override fun onDestroy() {
		if (current === this) current = null
		main.removeCallbacks(expireGuide)
		guideId?.let { GuideBridge.current?.send(it, "expired") }
		stopEngine()
		super.onDestroy()
	}

	override fun onBind(intent: Intent?): IBinder? = null

	private fun updateNotification(speed: Double, distance: Double) {
		val speedStr = "${speed.toInt()} km/h"
		val distanceStr = "${String.format(Locale.ROOT, "%.1f", distance).replace('.', ',')} km"
		notificationBuilder.setContentText("$speedStr  •  $distanceStr")
		if (guideId == null) notificationManager.notify(NOTIF_ID, notificationBuilder.build())
	}

	private fun ensureChannel() {
		if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
			val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
			if (nm.getNotificationChannel(CHANNEL_ID) == null) {
				nm.createNotificationChannel(
					NotificationChannel(CHANNEL_ID, "Location tracking", NotificationManager.IMPORTANCE_LOW)
				)
			}
		}
	}
}
