package com.hollybike.hollybike

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.graphics.drawable.Icon
import android.os.Build
import android.text.format.DateFormat
import com.hollybike.hollybike.tracking.RecordingNotification
import java.util.Date

/** Guidance and recording share one foreground slot. No graphical work delays a turn. */
internal class GuideNotification(
    private val context: Context,
    onPreviewReady: () -> Unit = {},
    private val dismiss: PendingIntent? = null,
    private val canPromote: () -> Boolean = { true },
) {
    private val manager = checkNotNull(context.getSystemService(NotificationManager::class.java))
    private val preview = RidePreview(onPreviewReady)

    init {
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(CHANNEL, context.getString(R.string.ride_guidance),
                NotificationManager.IMPORTANCE_LOW)
            channel.description = "Manœuvres, alertes et progression du trajet en cours"
            channel.setSound(null, null)
            channel.enableVibration(false)
            channel.setShowBadge(false)
            manager.createNotificationChannel(channel)
        }
    }

    fun enabled(): Boolean = manager.areNotificationsEnabled() &&
        (Build.VERSION.SDK_INT < 26 ||
            (manager.getNotificationChannel(CHANNEL)?.importance ?: 0) > NotificationManager.IMPORTANCE_NONE)

    fun resetPreview() = preview.reset()
    fun close() = preview.close()

    fun build(
        frame: Map<*, *>,
        open: PendingIntent,
        voice: PendingIntent,
        repeat: PendingIntent,
        end: PendingIntent,
        recording: RecordingNotification? = null,
        simple: Boolean = false,
        tryPromotion: Boolean = true,
    ): Notification {
        fun text(key: String) = (frame[key] as? String)?.trim()?.take(160)?.takeIf { it.isNotEmpty() }
        val prefs = RideSettings.read(context)
        val locked = context.rideLocked
        val privateRoute = frame["private"] != false
        if (privateRoute) preview.reset() else preview.update(frame)
        val eligible = tryPromotion && !simple && context.promotionAllowed(CHANNEL, prefs, canPromote)
        val layout = rideLayout(prefs.mode, Build.VERSION.SDK_INT, eligible, true, false, simple, locked)
        val direction = text("direction")
        val pending = frame["pending"] == true
        val progress = frame.number("progress", 0.0, ROUTE_MAX.toDouble())?.toInt()
            ?.takeUnless { pending || locked }
        val linking = frame["link"] == true
        val turn = turnIcon(direction)
        val label = context.getString(R.string.ride_guidance)
        val distance = frame.number("turnMeters", 0.0, 10000000.0)
        val distanceChip = distance?.let(::turnDistance)
        val publicTitle = if (prefs.lockDetails) {
            directionTitle(direction, pending, distance, text("gps"))
        } else label
        val publicDetail = if (prefs.lockDetails && direction != "gps") {
            context.getString(when (text("gps")) {
                "ok" -> R.string.ride_fix
                "weak" -> R.string.ride_weak
                "lost" -> R.string.ride_lost
                else -> R.string.ride_search
            })
        } else context.getString(R.string.ride_unlock)
        val publicIcon = if (prefs.lockDetails) turn else R.drawable.ic_stat_hollybike
        val title = if (locked) publicTitle else text("title") ?: context.getString(R.string.ride_search)
        val color = context.rideColor(!locked && frame["urgent"] == true)
        val redacted = context.rideBuilder(CHANNEL, open, publicTitle, publicIcon, guidance = true)
            .setContentText(publicDetail)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .build()
        val card = context.rideBuilder(CHANNEL, open, title, if (locked) publicIcon else turn, guidance = true)
            .setPublicVersion(redacted)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setColor(color)
        val arrived = (frame["progress"] as? Number)?.toInt() == ROUTE_MAX
        if (!arrived) {
            card.addAction(action(if (frame["voice"] == true) R.string.ride_mute else R.string.ride_unmute, voice))
            if (distance != null && !pending) card.addAction(action(R.string.ride_repeat, repeat))
            if (!locked && frame["canEnd"] == true) card.addAction(action(R.string.ride_stop_guidance, end))
        }
        val eta = frame.number("etaEpochMs", 1.0, 32503680000000.0)?.toLong()
        val chip = when {
            !prefs.lockDetails -> ""
            pending -> "Route"
            direction == "gps" -> "GPS"
            direction == "off" || direction == "wrong" -> "Écart"
            !locked && prefs.navigationChip == "eta" && eta != null ->
                DateFormat.getTimeFormat(context).format(Date(eta))
            else -> distanceChip ?: ""
        }
        if (locked) {
            return card.setContentText(publicDetail)
                .finishRide(layout, eligible, chip, dismiss)
        }
        val mode = if (linking) context.getString(R.string.ride_link) else label
        val active = frame["recording"] == true || recording != null
        card.setSubText(if (active) context.getString(R.string.ride_active, mode) else mode)
        val arrow = Icon.createWithResource(context, turn).setTint(color)
        val alert = text("alert")
        val detail = text("detail")?.takeUnless { it == "Sur le parcours" }
        val audio = text("audioIssue")
        val summary = text("summary")
        val recorded = recording?.recorded?.let { context.getString(R.string.ride_recorded, it) }
        val lines = listOfNotNull(alert, audio, detail, summary, recorded)
        card.setContentText(lines.joinToString(" · "))
        if (layout == RideLayout.PROGRESS && Build.VERSION.SDK_INT >= 36) {
            card.setLargeIcon(arrow).setContentText(lines.joinToString("\n"))
            val points = milestones(frame["stops"], progress, privateRoute || linking)
            NativeProgress.apply(card, context, color, progress, points, linking)
        } else if (layout == RideLayout.COCKPIT && Build.VERSION.SDK_INT >= 24) {
            val cockpit = RideCockpit(context, guidance = true)
            val charts = if (progress != null && context.resources.configuration.fontScale <= 1.3f) {
                preview.render(prefs, context.rideNight, context.resources.displayMetrics.density, progress)
            } else null
            cockpit.navigation(
                title, arrow, alert ?: audio ?: detail, summary,
                if (prefs.sync) recorded else null, progress, pending || direction == "gps",
            )
            cockpit.apply(card, charts)
        } else if (layout == RideLayout.STANDARD) {
            card.setLargeIcon(arrow)
            if (pending) card.setProgress(0, 0, true)
            else if (progress != null) card.setProgress(ROUTE_MAX, progress, false)
            if (lines.isNotEmpty()) card.setStyle(Notification.BigTextStyle().bigText(lines.joinToString("\n")))
        }
        return card.finishRide(layout, eligible, chip, dismiss) {
            if (prefs.mode == "auto") {
                build(frame, open, voice, repeat, end, recording, tryPromotion = false)
            } else null
        }
    }

    /** Never echo a free-form instruction, route label or ETA onto the lock screen. */
    private fun directionTitle(direction: String?, pending: Boolean, meters: Double?, gps: String?): String {
        if (pending) return context.getString(R.string.ride_route)
        val label = context.getString(when (direction) {
            "straight" -> R.string.ride_forward
            "left", "bearLeft", "sharpLeft" -> R.string.ride_turn_left
            "right", "bearRight", "sharpRight" -> R.string.ride_turn_right
            "turnBack" -> R.string.ride_back
            "circle" -> R.string.ride_circle
            "finish" -> R.string.ride_arrival
            "merge" -> R.string.ride_merge
            "off" -> R.string.ride_off
            "wrong" -> R.string.ride_wrong
            "gps" -> when (gps) {
                "lost" -> R.string.ride_lost
                "weak" -> R.string.ride_weak
                "ok" -> R.string.ride_fix
                else -> R.string.ride_search
            }
            else -> R.string.ride_guidance
        })
        return if (meters == null) label else "${turnDistance(meters)} · $label"
    }

    private fun action(label: Int, intent: PendingIntent): Notification.Action {
        val action = Notification.Action.Builder(null, context.getString(label), intent)
        if (Build.VERSION.SDK_INT >= 31 && label == R.string.ride_stop_guidance) {
            action.setAuthenticationRequired(true)
        }
        return action.build()
    }

    // Resource IDs let System UI tint the same vectors as the map, including
    // the status chip, without transferring bitmaps for every distance update.
    private fun turnIcon(direction: String?) = when (direction) {
        "straight" -> R.drawable.ic_guide_straight
        "left" -> R.drawable.ic_guide_left
        "right" -> R.drawable.ic_guide_right
        "bearLeft" -> R.drawable.ic_guide_bear_left
        "bearRight" -> R.drawable.ic_guide_bear_right
        "sharpLeft" -> R.drawable.ic_guide_sharp_left
        "sharpRight" -> R.drawable.ic_guide_sharp_right
        "turnBack" -> R.drawable.ic_guide_turn_back
        "circle" -> R.drawable.ic_guide_circle
        "finish" -> R.drawable.ic_guide_finish
        "merge" -> R.drawable.ic_guide_merge
        "gps" -> R.drawable.ic_guide_gps
        "off" -> R.drawable.ic_guide_off
        "wrong" -> R.drawable.ic_guide_wrong
        else -> R.drawable.ic_stat_hollybike
    }

    private companion object {
        const val CHANNEL = "ride_guidance"
    }
}
