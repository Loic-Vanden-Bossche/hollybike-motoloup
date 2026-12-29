package com.hollybike.hollybike

import android.app.ForegroundServiceStartNotAllowedException
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.view.WindowManager
import androidx.core.view.WindowCompat
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import com.hollybike.hollybike.auto.AutoPoint
import com.hollybike.hollybike.auto.AutoQuery
import com.hollybike.hollybike.auto.resolveAutoQuery
import com.hollybike.hollybike.tracking.RecordingNotification
import com.hollybike.hollybike.tracking.TrackingForegroundService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

private const val NAV_INTENT_CHANNEL = "com.hollybike/nav_intent"
private const val APP_LINK_CHANNEL = "com.hollybike/app_links"

private fun destination(name: String, point: AutoPoint?) =
	mapOf("name" to name, "point" to point?.let { listOf(it.lon, it.lat) })

// Explicit intents can bypass the manifest. Match the entire, unmodified URL
// so that alternate authorities, escaped path separators and fragments fail.
private val APP_LINK = Regex(
	"""https?://hollybike\.chbrx\.com/""" +
		"""(?:invite|events|polls|notifications|garage|places|fuel|weather|conditions|replay|roadbook""" +
		"""|(?:events|polls|users|journeys/view|user-journey)/[1-9][0-9]{0,9})""" +
		"""(?:\?[^#\\\p{Cntrl}\s]*)?""",
)

class MainActivity : FlutterActivity() {
	private var fieldAudio: FieldAudio? = null
	private var cycleSensors: CycleSensors? = null
	private var travelPdf: TravelPdf? = null
	private val channel = "com.hollybike/fgs_control"
	private var guideBridge: GuideBridge? = null
	private var releaseVoice: (() -> Unit)? = null
	private var settings: RideSettings? = null
	private var pendingLocal: Map<String, Any>? = null
	private val filmEncoder by lazy { FilmEncoder(cacheDir) }
	private val mediaPickerChannel = "com.hollybike/media_picker"
	private val singleMediaPickerRequestCode = 1101
	private val multipleMediaPickerRequestCode = 1102
	private var isUiResumed = false
	private var pendingLocationStart: Intent? = null
	private var pendingMediaPickerResult: MethodChannel.Result? = null

	// Nav intent: delivers the tracking event ID to Flutter when the user taps
	// the foreground-service notification.  pendingNavEventId holds the value
	// for cold-start taps (app was not running); warm-start taps are pushed
	// directly via navChannel.invokeMethod once the channel is ready.
	private var navChannel: MethodChannel? = null
	private var pendingNavEventId: Int? = null
	private var pendingStopOwner: String? = null
	private var appLinkChannel: MethodChannel? = null
	private var pendingAppLink: Any? = null

	companion object {
		@JvmStatic
		var uiMessenger: BinaryMessenger? = null
	}

	private fun prepareIntent(incoming: Intent, restored: Boolean = false): Intent {
		val navigate = when (incoming.action) {
			"androidx.car.app.action.NAVIGATE", "android.intent.action.NAVIGATE" -> true
			Intent.ACTION_VIEW -> false
			else -> return incoming
		}
		if (!restored && (incoming.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) == 0) {
			val url = incoming.dataString
			val link = when {
				navigate -> AutoQuery.parse(url)?.takeIf { TrackingForegroundService.current?.guideId == null }
					?.let { destination(it.text, it.point) }
				url != null && url.length <= 4096 && APP_LINK.matches(url) -> url
				else -> null
			}
			if (link != null) {
				pendingAppLink = link
				appLinkChannel?.invokeMethod("available", null)
			}
		}
		// External extras must never be treated as tracking or notification taps.
		// Keep tokens and destinations out of the intent seen by Flutter plugins.
		return Intent(this, MainActivity::class.java).setAction(Intent.ACTION_MAIN)
	}

	override fun onCreate(savedInstanceState: Bundle?) {
		intent?.let { setIntent(prepareIntent(it, restored = savedInstanceState != null)) }
		super.onCreate(savedInstanceState)
		WindowCompat.setDecorFitsSystemWindows(window, false)
		if (savedInstanceState == null) intent?.let { routeRideTap(it, cold = true) }
	}

	override fun onNewIntent(intent: Intent) {
		val incoming = prepareIntent(intent)
		super.onNewIntent(incoming)
		setIntent(incoming)
		routeRideTap(incoming, cold = false)
	}

	private fun routeRideTap(intent: Intent, cold: Boolean) {
		if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return
		val service = TrackingForegroundService.current ?: return
		val channel = if (cold) null else navChannel
		when (intent.action) {
			GuideBridge.OPEN -> {
				val id = intent.getStringExtra("id") ?: return
				service.openGuide(id, intent.getBooleanExtra("confirm", false))
				return
			}
			RecordingNotification.OPEN_LOCAL -> {
				val id = intent.getStringExtra("id") ?: return
				if (!service.ownsLocal(id) || service.guideId != null) return
				val tap = mapOf("id" to id, "change" to intent.getBooleanExtra("change", false))
				if (channel != null) channel.invokeMethod("openLocalRecording", tap)
				else pendingLocal = tap
				return
			}
		}
		val eventId = intent.getIntExtra(TrackingForegroundService.EXTRA_TRACKING_EVENT_ID, -1)
		val owner = intent.getStringExtra("trackingOwner")
		if (!service.ownsShared(eventId, owner)) return
		val change = intent.getBooleanExtra(TrackingForegroundService.EXTRA_AUTO_TERMINATE, false)
		val stopOwner = owner?.takeIf { change && service.canStopShared() }
		if (channel == null) {
			pendingNavEventId = eventId
			pendingStopOwner = stopOwner
		} else if (stopOwner != null) {
			channel.invokeMethod("terminateTrackingJourney", mapOf("eventId" to eventId, "owner" to stopOwner))
		} else channel.invokeMethod("openTrackingEvent", eventId)
	}

	override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
		cycleSensors?.close()
		travelPdf?.close()
		travelPdf = null
		cycleSensors = null
		appLinkChannel?.setMethodCallHandler(null)
		appLinkChannel = null
		guideBridge?.dispose()
		guideBridge = null
		if (uiMessenger === flutterEngine.dartExecutor.binaryMessenger) uiMessenger = null
		releaseVoice?.invoke()
		releaseVoice = null
		settings?.dispose()
		settings = null
		filmEncoder.dispose()
		super.cleanUpFlutterEngine(flutterEngine)
	}

	override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
		super.configureFlutterEngine(flutterEngine)
		flutterEngine.plugins.add(SessionStoreLock())
		releaseVoice = NavigationVoice.bind(this, flutterEngine.dartExecutor.binaryMessenger)
		settings = RideSettings(this, flutterEngine.dartExecutor.binaryMessenger) {
			runOnUiThread { TrackingForegroundService.current?.refreshPresentation() }
		}
		SystemActions(this).register(flutterEngine.dartExecutor.binaryMessenger)
		registerOfflineDevice(flutterEngine.dartExecutor.binaryMessenger)
		fieldAudio = FieldAudio(this, flutterEngine.dartExecutor.binaryMessenger)
		cycleSensors = CycleSensors(this, flutterEngine.dartExecutor.binaryMessenger)
		travelPdf = TravelPdf(this, flutterEngine.dartExecutor.binaryMessenger)
		filmEncoder.register(flutterEngine.dartExecutor.binaryMessenger)
		uiMessenger = flutterEngine.dartExecutor.binaryMessenger
		guideBridge = GuideBridge(applicationContext, flutterEngine.dartExecutor.binaryMessenger) { isUiResumed }

		appLinkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APP_LINK_CHANNEL)
		appLinkChannel?.setMethodCallHandler { call, result ->
			when (call.method) {
				"take" -> result.success(pendingAppLink.also { pendingAppLink = null })
				"resolveNavigation" -> {
					val query = (call.arguments as? String)?.let { AutoQuery.search(it) }
					if (query == null || !isUiResumed || TrackingForegroundService.current?.guideId != null) {
						result.success(null)
					} else {
						resolveAutoQuery(applicationContext, query) { matches ->
							if (!isUiResumed || TrackingForegroundService.current?.guideId != null) {
								result.success(null)
							} else if (matches.error != null) {
								result.error("address_${matches.error.name}", matches.error.label, null)
							} else {
								result.success(matches.places.map { destination(it.label, it.point) })
							}
						}
					}
				}
				else -> result.notImplemented()
			}
		}

		// Flutter calls getPendingNavEventId once on startup to handle cold-start
		// notification taps.  Warm-start taps are pushed via invokeMethod in onNewIntent.
		navChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NAV_INTENT_CHANNEL)
		navChannel!!.setMethodCallHandler { call, result ->
			when (call.method) {
				"canFinishShared" -> {
					val service = TrackingForegroundService.current
					val event = call.argument<Int>("eventId") ?: -1
					result.success(service != null && isUiResumed &&
						service.ownsShared(event, call.argument<String>("owner")) && service.canStopShared())
				}
				"getPendingNavIntent" -> {
					if (pendingLocal != null) {
						result.success(pendingLocal)
						pendingLocal = null
					} else if (pendingNavEventId != null) {
						result.success(mapOf("eventId" to pendingNavEventId, "owner" to pendingStopOwner))
					} else {
						result.success(null)
					}
					pendingNavEventId = null
					pendingStopOwner = null
				}
				else -> result.notImplemented()
			}
		}

		MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.hollybike/ride_display")
			.setMethodCallHandler { call, result ->
				if (call.method != "keepAwake") {
					result.notImplemented()
					return@setMethodCallHandler
				}
				val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
				if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
				result.success(null)
			}

		MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.hollybike/qr")
			.setMethodCallHandler { call, result ->
				if (call.method != "scan") {
					result.notImplemented()
					return@setMethodCallHandler
				}
				val options = GmsBarcodeScannerOptions.Builder()
					.setBarcodeFormats(Barcode.FORMAT_QR_CODE)
					.build()
				GmsBarcodeScanning.getClient(this, options).startScan()
					.addOnSuccessListener { result.success(it.rawValue) }
					.addOnCanceledListener { result.success(null) }
					.addOnFailureListener { result.error("scan_failed", it.message, null) }
			}

		MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
			.setMethodCallHandler { call, result ->
				when (call.method) {
					"startLocation" -> {
						pendingLocationStart = null
						val token = call.argument<String>("token") ?: ""
						val host = call.argument<String>("host") ?: ""
						val eventId = call.argument<Int>("eventId") ?: 0
						val intent = TrackingForegroundService.newTrackingIntent(this)
							.putExtra("account", call.argument<String>("account"))
							.putExtra(TrackingForegroundService.EXTRA_TOKEN, token)
							.putExtra(TrackingForegroundService.EXTRA_REFRESH_TOKEN, call.argument<String>("refreshToken"))
							.putExtra(TrackingForegroundService.EXTRA_DEVICE_ID, call.argument<String>("deviceId"))
							.putExtra(TrackingForegroundService.EXTRA_HOST, host)
							.putExtra(TrackingForegroundService.EXTRA_EVENT_ID, eventId)
						startForegroundServiceSafely(
							intent = intent,
							storePending = { pendingLocationStart = intent },
						)
						result.success(null)
					}

					"isTracking" -> result.success(TrackingForegroundService.running)
					"stopLocation" -> {
						pendingLocationStart = null
						TrackingForegroundService.cancelTracking { saved ->
							if (saved) result.success(null)
							else result.error("journal", "Sauvegarde GPS non confirmée", null)
						}
					}

					"hasManifestPermission" -> {
						val permission = call.argument<String>("permission")
						if (permission.isNullOrBlank()) {
							result.success(false)
						} else {
							result.success(hasManifestPermission(permission))
						}
					}

					else -> result.notImplemented()
				}
			}

		MethodChannel(flutterEngine.dartExecutor.binaryMessenger, mediaPickerChannel)
			.setMethodCallHandler { call, result ->
				when (call.method) {
					"pickGalleryImages" -> {
						if (pendingMediaPickerResult != null) {
							result.error("picker_busy", "A media picker request is already in progress.", null)
							return@setMethodCallHandler
						}

						pendingMediaPickerResult = result
						val multiple = call.argument<Boolean>("multiple") == true
						launchMediaPicker(multiple)
					}

					else -> result.notImplemented()
				}
			}
	}

	override fun onResume() {
		super.onResume()
		isUiResumed = true
		TrackingForegroundService.current?.refreshPresentation()
		drainPendingForegroundStarts()
	}

	override fun onPause() {
		fieldAudio?.clear()
		isUiResumed = false
		super.onPause()
	}

	@Deprecated("Deprecated in Java")
	override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
		super.onActivityResult(requestCode, resultCode, data)

		if (requestCode != singleMediaPickerRequestCode && requestCode != multipleMediaPickerRequestCode) {
			return
		}

		val result = pendingMediaPickerResult ?: return
		pendingMediaPickerResult = null

		if (resultCode != RESULT_OK || data == null) {
			result.success(emptyList<Map<String, Any?>>())
			return
		}

		val uris = extractUris(data)
		result.success(uris.mapNotNull(::buildPickedMediaPayload))
	}

	private fun drainPendingForegroundStarts() {
		pendingLocationStart?.let { intent ->
			pendingLocationStart = null
			startForegroundServiceSafely(
				intent = intent,
				storePending = { pendingLocationStart = intent },
			)
		}
	}

	private fun startForegroundServiceSafely(
		intent: Intent,
		storePending: () -> Unit,
	) {
		try {
			if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !isUiResumed) {
				storePending()
				return
			}

			if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
				startForegroundService(intent)
			} else {
				startService(intent)
			}
		} catch (_: ForegroundServiceStartNotAllowedException) {
			storePending()
		} catch (_: IllegalStateException) {
			storePending()
		}
	}

	private fun hasManifestPermission(permission: String): Boolean {
		val requestedPermissions = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
			packageManager.getPackageInfo(
				packageName,
				PackageManager.PackageInfoFlags.of(PackageManager.GET_PERMISSIONS.toLong()),
			).requestedPermissions
		} else {
			@Suppress("DEPRECATION")
			packageManager.getPackageInfo(packageName, PackageManager.GET_PERMISSIONS).requestedPermissions
		}

		return requestedPermissions?.contains(permission) == true
	}

	private fun launchMediaPicker(multiple: Boolean) {
		val intent = Intent(Intent.ACTION_PICK, MediaStore.Images.Media.EXTERNAL_CONTENT_URI).apply {
			type = "image/*"
			putExtra(Intent.EXTRA_ALLOW_MULTIPLE, multiple)
			addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
		}

		startActivityForResult(
			Intent.createChooser(intent, null),
			if (multiple) multipleMediaPickerRequestCode else singleMediaPickerRequestCode,
		)
	}

	private fun extractUris(data: Intent): List<Uri> {
		val uris = mutableListOf<Uri>()
		data.data?.let(uris::add)

		val clipData = data.clipData
		if (clipData != null) {
			for (index in 0 until clipData.itemCount) {
				clipData.getItemAt(index).uri?.let(uris::add)
			}
		}

		return uris.distinct()
	}

	private fun buildPickedMediaPayload(uri: Uri): Map<String, Any?>? {
		return try {
			val copiedFile = copyUriToCache(uri) ?: return null
			mapOf("path" to copiedFile.absolutePath)
		} catch (_: Exception) {
			null
		}
	}

	private fun copyUriToCache(uri: Uri): File? {
		val fileName = queryDisplayName(uri) ?: "picked_${System.currentTimeMillis()}.jpg"
		val pickerCacheDir = File(cacheDir, "native_gallery_picker").apply { mkdirs() }
		val outputFile = File(pickerCacheDir, "${System.currentTimeMillis()}_$fileName")

		contentResolver.openInputStream(uri)?.use { input ->
			FileOutputStream(outputFile).use { output ->
				input.copyTo(output)
			}
		} ?: return null

		return outputFile
	}

	private fun queryDisplayName(uri: Uri): String? {
		val projection = arrayOf(OpenableColumns.DISPLAY_NAME)
		val cursor: Cursor = contentResolver.query(uri, projection, null, null, null) ?: return null
		cursor.use {
			if (!it.moveToFirst()) {
				return null
			}

			val index = it.getColumnIndex(OpenableColumns.DISPLAY_NAME)
			if (index == -1) {
				return null
			}

			return it.getString(index)
		}
	}
}
