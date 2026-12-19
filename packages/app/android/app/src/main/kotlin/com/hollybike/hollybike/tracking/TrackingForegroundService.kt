package com.hollybike.hollybike.tracking

import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import com.hollybike.hollybike.MainActivity
import com.hollybike.hollybike.SessionStoreLock
import com.hollybike.hollybike.R
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

@SuppressLint("InlinedApi")
class TrackingForegroundService : Service() {

	companion object {
		@Volatile
		var running = false
			private set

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

	private var engine: FlutterEngine? = null
	private var fromServiceChannel: MethodChannel? = null

	// Stored so updateNotification() can mutate and re-post without rebuilding from scratch.
	private lateinit var notificationManager: NotificationManager
	private lateinit var notificationBuilder: NotificationCompat.Builder

	override fun onCreate() {
		super.onCreate()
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

		startForeground(NOTIF_ID, notificationBuilder.build())

		val loader = FlutterInjector.instance().flutterLoader()
		loader.startInitialization(applicationContext)
		loader.ensureInitializationComplete(applicationContext, null)

		engine = FlutterEngine(this).also { it.plugins.add(SessionStoreLock()) }

		val entrypoint = DartExecutor.DartEntrypoint(loader.findAppBundlePath(), DART_ENTRYPOINT)
		engine!!.dartExecutor.executeDartEntrypoint(entrypoint)

		fromServiceChannel = MethodChannel(engine!!.dartExecutor.binaryMessenger, LOC_CHANNEL)
		fromServiceChannel!!.setMethodCallHandler { call, result ->
			when (call.method) {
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
					stopSelf()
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
		val token = intent?.getStringExtra(EXTRA_TOKEN) ?: ""
		val host  = intent?.getStringExtra(EXTRA_HOST) ?: ""
		val eventId = intent?.getIntExtra(EXTRA_EVENT_ID, 0) ?: 0
		if (intent == null || token.isBlank() || host.isBlank() || eventId <= 0) {
			stopSelf(startId)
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
		notificationManager.notify(NOTIF_ID, notificationBuilder.build())

		running = true
		fromServiceChannel?.invokeMethod("start", mapOf(
			EXTRA_TOKEN to token,
			EXTRA_HOST to host,
			EXTRA_EVENT_ID to eventId,
			EXTRA_REFRESH_TOKEN to intent.getStringExtra(EXTRA_REFRESH_TOKEN),
			EXTRA_DEVICE_ID to intent.getStringExtra(EXTRA_DEVICE_ID),
		), object : MethodChannel.Result {
			override fun success(result: Any?) = Unit
			override fun error(code: String, message: String?, details: Any?) = failed()
			override fun notImplemented() = failed()
			private fun failed() {
				MainActivity.uiMessenger?.let { messenger ->
					MethodChannel(messenger, UI_BRIDGE_CHANNEL).invokeMethod("recordingFailed", null)
				}
				stopSelf(startId)
			}
		})
		return START_NOT_STICKY
	}

	override fun onDestroy() {
		running = false
		try {
			fromServiceChannel?.invokeMethod("stop", null)
		} catch (_: Exception) {}

		Handler(Looper.getMainLooper()).postDelayed({
			try { engine?.destroy() } catch (_: Exception) {}
			engine = null
			fromServiceChannel = null
		}, 1200)

		super.onDestroy()
	}

	override fun onBind(intent: Intent?): IBinder? = null

	private fun updateNotification(speed: Double, distance: Double) {
		val speedStr = "${speed.toInt()} km/h"
		val distanceStr = "${String.format(Locale.ROOT, "%.1f", distance).replace('.', ',')} km"
		notificationBuilder.setContentText("$speedStr  •  $distanceStr")
		notificationManager.notify(NOTIF_ID, notificationBuilder.build())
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
