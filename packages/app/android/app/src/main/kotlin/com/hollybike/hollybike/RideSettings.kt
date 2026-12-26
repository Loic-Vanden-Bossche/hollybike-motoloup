package com.hollybike.hollybike

import android.app.Activity
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.provider.Settings
import com.hollybike.hollybike.tracking.TrackingForegroundService
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

internal data class RidePreferences(
    val mode: String = "auto",
    val metrics: List<String> = listOf("distance", "duration", "speed"),
    val promote: Boolean = true,
    val trackingChip: String = "distance",
    val navigationChip: String = "turn",
    val trace: Boolean = true,
    val elevation: Boolean = false,
    val gps: Boolean = true,
    val sync: Boolean = true,
    val summary: Boolean = true,
    val lockDetails: Boolean = true,
) {
    fun values(): Map<String, Any> = mapOf(
        "mode" to mode,
        "metrics" to metrics,
        "promote" to promote,
        "trackingChip" to trackingChip,
        "navigationChip" to navigationChip,
        "trace" to trace,
        "elevation" to elevation,
        "gps" to gps,
        "sync" to sync,
        "summary" to summary,
        "lockDetails" to lockDetails,
    )

    companion object {
        private val default = RidePreferences()
        private val available = setOf("distance", "duration", "speed", "average", "altitude", "ascent")

        /** Accept the ordered channel list and its compact SharedPreferences encoding. */
        fun from(values: Map<*, *>): RidePreferences {
            val metrics = when (val input = values["metrics"]) {
                is List<*> -> input
                is String -> input.split(',')
                else -> emptyList<String>()
            }.filterIsInstance<String>().filter { it in available }.distinct().take(3)
            return RidePreferences(
                mode = (values["mode"] as? String)
                    ?.takeIf { it in listOf("auto", "live", "cockpit", "minimal") } ?: default.mode,
                metrics = metrics.ifEmpty { default.metrics },
                promote = values["promote"] as? Boolean ?: default.promote,
                trackingChip = if (values["trackingChip"] == "duration") "duration" else default.trackingChip,
                navigationChip = if (values["navigationChip"] == "eta") "eta" else default.navigationChip,
                trace = values["trace"] as? Boolean ?: default.trace,
                elevation = values["elevation"] as? Boolean ?: default.elevation,
                gps = values["gps"] as? Boolean ?: default.gps,
                sync = values["sync"] as? Boolean ?: default.sync,
                summary = values["summary"] as? Boolean ?: default.summary,
                lockDetails = values["lockDetails"] as? Boolean ?: default.lockDetails,
            )
        }
    }
}

/** Device settings, independent from server alerts and guidance speech preferences.
 * The service reads the same snapshot with or without a Flutter engine. */
internal class RideSettings(
    private val activity: Activity,
    messenger: BinaryMessenger,
    private val onChanged: () -> Unit,
) {
    companion object {
        private fun store(context: Context) =
            context.getSharedPreferences("ride_notifications", Context.MODE_PRIVATE)

        fun read(context: Context): RidePreferences = try {
            RidePreferences.from(store(context).all)
        } catch (_: RuntimeException) {
            // Do not assume consent if storage is inaccessible.
            RidePreferences(summary = false, lockDetails = false, trace = false)
        }

        fun canPromote(context: Context): Boolean = promotion(context) == true

        private fun promotion(context: Context): Boolean? {
            if (Build.VERSION.SDK_INT < 36) return null
            return try {
                val manager = context.getSystemService(NotificationManager::class.java) ?: return null
                manager.areNotificationsEnabled() && manager.canPostPromotedNotifications()
            } catch (_: RuntimeException) {
                null
            }
        }
    }

    private val channel = MethodChannel(
        messenger, "com.hollybike/ride_settings",
        StandardMethodCodec.INSTANCE, messenger.makeBackgroundTaskQueue(),
    )
    private var disposed = false

    init {
        // A serial platform queue keeps the atomic disk write off the main/GPS thread.
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "summary" -> result.success(read(activity).summary)
                    "openPromotion" -> activity.runOnUiThread { result.success(!disposed && openPromotion()) }
                    "read", "save" -> {
                        val prefs = store(activity)
                        val before = RidePreferences.from(prefs.all)
                        val after = if (call.method == "save") {
                            val patch = requireNotNull(call.arguments as? Map<*, *>)
                            val values = before.values().toMutableMap()
                            for ((key, value) in patch) {
                                if (key is String && value != null && key in values) values[key] = value
                            }
                            RidePreferences.from(values)
                        } else before
                        val changed = after != before
                        if (changed && !write(prefs, after)) {
                            // commit() updates the in-memory cache even if the disk write fails.
                            write(prefs, before)
                            result.error("save", "Ride settings could not be saved", null)
                            return@setMethodCallHandler
                        }
                        activity.runOnUiThread {
                            if (disposed) return@runOnUiThread
                            try {
                                if (changed) onChanged()
                                result.success(after.values() + capabilities())
                            } catch (_: RuntimeException) {
                                result.error("unavailable", "Ride status is unavailable", null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            } catch (_: RuntimeException) {
                result.error("unavailable", "Ride settings are unavailable", null)
            }
        }
    }

    private fun write(prefs: SharedPreferences, selection: RidePreferences): Boolean {
        // v1 is the first local schema. Preserve unknown keys across upgrades.
        val version = (prefs.all["version"] as? Int ?: 1).coerceAtLeast(1)
        val editor = prefs.edit().putInt("version", version)
        for ((key, value) in selection.values()) {
            when (value) {
                is String -> editor.putString(key, value)
                is Boolean -> editor.putBoolean(key, value)
                is List<*> -> editor.putString(key, value.joinToString(","))
            }
        }
        return editor.commit()
    }

    private fun capabilities(): Map<String, Any> {
        val manager = activity.getSystemService(NotificationManager::class.java)
        val promotion = promotion(activity)
        // Report the default of a channel that has not been created yet.
        fun importance(id: String, default: Int = NotificationManager.IMPORTANCE_LOW): Int =
            if (Build.VERSION.SDK_INT >= 26) manager?.getNotificationChannel(id)?.importance ?: default
            else NotificationManager.IMPORTANCE_LOW
        return mapOf(
            "supportsLive" to (promotion != null),
            "metricStyle" to (Build.VERSION.SDK_INT >= 37),
            "canPromote" to (promotion == true),
            "notifications" to (manager?.areNotificationsEnabled() == true),
            "tracking" to importance("tracking_channel"),
            "guidance" to importance(GuideNotification.CHANNEL, NotificationManager.IMPORTANCE_DEFAULT),
            "recap" to importance("rides_recap"),
            "guiding" to (TrackingForegroundService.current?.guideId != null),
        )
    }

    // Flutter falls back to the existing general notification settings shortcut.
    private fun openPromotion(): Boolean {
        if (Build.VERSION.SDK_INT < 36) return false
        return try {
            activity.startActivity(
                Intent(Settings.ACTION_APP_NOTIFICATION_PROMOTION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName),
            )
            true
        } catch (_: RuntimeException) {
            false
        }
    }

    fun dispose() {
        disposed = true
        channel.setMethodCallHandler(null)
    }
}
