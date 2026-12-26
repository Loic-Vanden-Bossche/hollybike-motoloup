package com.hollybike.hollybike.tracking

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.os.SystemClock
import com.hollybike.hollybike.MainActivity
import com.hollybike.hollybike.NativeMetrics
import com.hollybike.hollybike.R
import com.hollybike.hollybike.RideCharts
import com.hollybike.hollybike.RideCockpit
import com.hollybike.hollybike.RideLayout
import com.hollybike.hollybike.RidePreferences
import com.hollybike.hollybike.RidePreview
import com.hollybike.hollybike.RideReadings
import com.hollybike.hollybike.RideSettings
import com.hollybike.hollybike.Signal
import com.hollybike.hollybike.distanceText
import com.hollybike.hollybike.finishRide
import com.hollybike.hollybike.label
import com.hollybike.hollybike.promotionAllowed
import com.hollybike.hollybike.rideBuilder
import com.hollybike.hollybike.rideColor
import com.hollybike.hollybike.rideLayout
import com.hollybike.hollybike.rideLocked
import com.hollybike.hollybike.rideNight
import com.hollybike.hollybike.trackingChip
import java.util.UUID

/** One card per recording, kept warm while guidance owns the foreground slot. */
internal class RecordingNotification(
    private val context: Context,
    private val eventId: Int? = null,
    private val localId: String? = null,
    private val personal: Boolean = false,
    onPreviewReady: () -> Unit = {},
    private val dismiss: PendingIntent? = null,
    private val canPromote: () -> Boolean = { true },
) {
    companion object {
        private const val CHANNEL = "tracking_channel"
        const val OPEN_LOCAL = "com.hollybike.OPEN_RECORDING"

        fun ensureChannel(manager: NotificationManager) {
            if (Build.VERSION.SDK_INT < 26) return
            val channel = NotificationChannel(
                CHANNEL, "Enregistrement GPS", NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Trajets du club, balades personnelles et suivi hors connexion"
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            }
            manager.createNotificationChannel(channel)
        }
    }

    val owner: String = UUID.randomUUID().toString()
    private val open = launch(false)
    private val control = launch(true)
    private val data = RideReadings()
    private val preview = RidePreview(onPreviewReady)
    private var rendered: Content? = null
    val freshFor: Long get() = data.freshFor(SystemClock.elapsedRealtime())
    val recorded: String? get() = data.meters?.let { distanceText(it) }

    internal fun canStop(): Boolean = data.stopped(SystemClock.elapsedRealtime()) &&
        (eventId != null || personal || data.canFinish)

    fun close() = preview.close()
    fun resetPreview() = preview.reset()

    private fun launch(change: Boolean): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        if (eventId != null) {
            intent.putExtra(TrackingForegroundService.EXTRA_TRACKING_EVENT_ID, eventId)
                .putExtra(TrackingForegroundService.EXTRA_AUTO_TERMINATE, change)
                .putExtra("trackingOwner", owner)
        } else {
            intent.setAction(OPEN_LOCAL)
                .putExtra("id", localId)
                .putExtra("change", change)
        }
        // Invalidate controls held by an old notification. Never retarget an
        // earlier Finish tap to the next journey on this device.
        return PendingIntent.getActivity(
            context, if (change) 445 else 444, intent,
            PendingIntent.FLAG_CANCEL_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun record(args: Map<*, *>) {
        if (data.read(args, SystemClock.elapsedRealtime(), System.currentTimeMillis())) preview.update(args)
    }

    private data class Content(
        val layout: RideLayout, val promote: Boolean, val prefs: RidePreferences,
        val title: String, val values: List<String>, val status: String?, val base: Long?,
        val action: Int?, val chip: String?, val color: Int, val charts: RideCharts?,
    )

    /** Only visual changes publish. Android runs the stopwatch from its monotonic base. */
    fun build(force: Boolean = false, simple: Boolean = false, tryPromotion: Boolean = true): Notification? {
        val now = SystemClock.elapsedRealtime()
        val prefs = RideSettings.read(context)
        val locked = context.rideLocked
        val signal = data.signal(now)
        val gps = context.getString(when (signal) {
            Signal.SEARCHING -> R.string.ride_search
            Signal.LOST -> R.string.ride_lost
            Signal.WEAK -> R.string.ride_weak
            Signal.OK -> R.string.ride_fix
        })
        val status = context.getString(when {
            personal -> R.string.ride_personal
            eventId == null -> R.string.ride_local
            signal == Signal.LOST || signal == Signal.SEARCHING -> R.string.ride_waiting
            !data.connected -> R.string.ride_reconnecting
            else -> R.string.ride_sharing
        })
        val alert = signal != Signal.OK || eventId != null && !data.connected
        val label = context.getString(R.string.ride_track)
        val publicTitle = if (prefs.lockDetails) gps else label
        val selected = if (prefs.mode == "minimal") listOf("distance", "duration") else prefs.metrics
        val metrics = if (locked) emptyList() else data.metrics(selected, now)
        val eligible = tryPromotion && !simple && context.promotionAllowed(CHANNEL, prefs, canPromote)
        val layout = rideLayout(prefs.mode, Build.VERSION.SDK_INT, eligible, false, metrics.isNotEmpty(), simple, locked)
        val values = metrics.filter { it.name != "duration" }.map {
            val value = "${it.text} ${it.unit}"
            if (it.name in listOf("distance", "speed")) value else "${it.label(context)} $value"
        }
        val line = values.joinToString(" · ").ifBlank { null }
        val base = metrics.firstOrNull { it.name == "duration" }?.value?.toLong()
        val title = when {
            locked -> publicTitle
            signal != Signal.OK -> gps
            eventId != null && !data.connected -> status
            layout == RideLayout.COCKPIT && !prefs.sync -> label
            else -> status
        }
        val detail = when {
            locked -> context.getString(R.string.ride_unlock)
            title != status && (layout != RideLayout.COCKPIT || prefs.sync || signal != Signal.OK) -> status
            layout == RideLayout.COCKPIT && signal == Signal.OK && prefs.gps -> gps
            else -> null
        }
        val action = when {
            locked || !canStop() -> null
            personal -> R.string.ride_pause
            else -> R.string.ride_finish
        }
        val chip = trackingChip(
            prefs.lockDetails, locked, signal, prefs.trackingChip == "duration" && base != null, data.meters,
        )
        val color = context.rideColor(alert && !locked)
        val charts = if (layout == RideLayout.COCKPIT && context.resources.configuration.fontScale <= 1.3f) {
            preview.render(prefs, context.rideNight, context.resources.displayMetrics.density)
        } else null
        val content = Content(layout, eligible, prefs, title, values, detail, base, action, chip, color, charts)
        if (!force && rendered == content) return null
        val icon = R.drawable.ic_stat_hollybike
        val redacted = context.rideBuilder(CHANNEL, open, publicTitle, icon)
            .setContentText(context.getString(R.string.ride_unlock))
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .build()
        val card = context.rideBuilder(CHANNEL, open, title, icon)
            .setPublicVersion(redacted)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setColor(color)
            .setContentText(line ?: detail)
        if (action != null) {
            val button = Notification.Action.Builder(null, context.getString(action), control)
            if (Build.VERSION.SDK_INT >= 31) button.setAuthenticationRequired(true)
            card.addAction(button.build())
        }
        if (base != null && layout != RideLayout.METRICS && layout != RideLayout.COCKPIT) {
            card.setWhen(System.currentTimeMillis() - (now - base))
                .setShowWhen(true).setUsesChronometer(true)
        }
        if (layout == RideLayout.METRICS && Build.VERSION.SDK_INT >= 37) {
            NativeMetrics.apply(card, context, metrics, prefs.trackingChip.takeIf { prefs.lockDetails })
        } else if (layout == RideLayout.COCKPIT && Build.VERSION.SDK_INT >= 24) {
            val cockpit = RideCockpit(context, guidance = false)
            cockpit.tracking(title, line, detail, metrics)
            cockpit.apply(card, charts)
        } else if (layout == RideLayout.STANDARD && !locked) {
            card.setLargeIcon(Icon.createWithResource(context, R.drawable.ic_track_moto))
            card.setStyle(Notification.BigTextStyle().bigText(listOfNotNull(line, detail).joinToString("\n")))
        }
        val notice = card.finishRide(layout, eligible, chip, dismiss) {
            if (prefs.mode == "auto" && !locked) {
                return@finishRide build(force = true, tryPromotion = false)
            }
            null
        }
        rendered = content
        return notice
    }
}
