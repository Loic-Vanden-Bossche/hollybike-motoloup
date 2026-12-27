package com.hollybike.hollybike

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.car.app.notification.CarAppExtender
import androidx.car.app.notification.CarPendingIntent
import com.hollybike.hollybike.auto.AutoConnection
import com.hollybike.hollybike.auto.HollyBikeCarService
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
        ensureChannel(context)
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
        // Keep the latest preview for the next unlock without drawing it now.
        if (privateRoute) preview.reset() else preview.update(frame)
        val eligible = tryPromotion && !simple && context.promotionAllowed(CHANNEL, prefs, canPromote)
        val layout = rideLayout(prefs.mode, Build.VERSION.SDK_INT, eligible, true, false, simple, locked)
        val publicInfo = PublicGuidance.from(frame, prefs.lockDetails)
        val redacted = publicCard(open, publicInfo, simple)
        val arrived = (frame["progress"] as? Number)?.toInt() == ROUTE_MAX
        val voiceAction = if (frame["voice"] == true) R.string.ride_mute else R.string.ride_unmute
        // The actual posted card is already redacted. System UI can render it
        // directly while locked, including as a Live Update if it is eligible.
        if (locked) {
            if (prefs.lockDetails && !arrived && !simple) {
                redacted.addAction(action(voiceAction, voice))
                if (publicInfo.distance != null) redacted.addAction(action(R.string.ride_repeat, repeat))
            }
            extendForAuto(redacted, frame)
            return redacted.finishRide(layout, eligible, publicInfo.chip, dismiss)
        }

        val direction = text("direction")
        val pending = frame["pending"] == true
        val progress = frame.number("progress", 0.0, ROUTE_MAX.toDouble())?.toInt()
            ?.takeUnless { pending }
        val linking = frame["link"] == true
        val turn = turnIcon(direction)
        val label = context.getString(R.string.ride_guidance)
        val distance = frame.number("turnMeters", 0.0, 10000000.0)
        val distanceChip = distance?.let(::turnDistance)
        val instruction = text("title") ?: context.getString(R.string.ride_search)
        val title = if (frame["simulation"] == true) "Simulation · $instruction" else instruction
        val color = context.rideColor(frame["urgent"] == true)
        val card = context.rideBuilder(CHANNEL, open, title, turn, guidance = true)
            .setPublicVersion(redacted.build())
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setColor(color)
        if (!arrived) {
            card.addAction(action(voiceAction, voice))
            if (distance != null && !pending) card.addAction(action(R.string.ride_repeat, repeat))
            if (frame["canEnd"] == true) card.addAction(action(R.string.ride_stop_guidance, end))
        }
        val eta = frame.number("etaEpochMs", 1.0, 32503680000000.0)?.toLong()
        val chip = when {
            !prefs.lockDetails -> ""
            pending -> "Route"
            direction == "gps" -> "GPS"
            direction == "off" || direction == "wrong" -> "Écart"
            prefs.navigationChip == "eta" && eta != null ->
                DateFormat.getTimeFormat(context).format(Date(eta))
            else -> distanceChip ?: ""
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
        extendForAuto(card, frame)
        return card.finishRide(layout, eligible, chip, dismiss) {
            if (prefs.mode == "auto") {
                build(frame, open, voice, repeat, end, recording, tryPromotion = false)
            } else null
        }
    }

    // Extend the same foreground card. Only the maneuver and distance are
    // mirrored in the host rail, never street names, the plan or account data.
    private fun extendForAuto(builder: Notification.Builder, frame: Map<*, *>) {
        if (!AutoConnection.connected) return
        try {
            val intent = CarPendingIntent.getCarApp(context, 446,
                Intent(context, HollyBikeCarService::class.java), PendingIntent.FLAG_UPDATE_CURRENT)
            val direction = frame["direction"] as? String
            val title = (frame["title"] as? String)?.take(100) ?: "Guidage GPS"
            builder.setCategory(Notification.CATEGORY_NAVIGATION)
            CarAppExtender.Builder()
                .setContentTitle(title)
                .setContentText(if (frame["simulation"] == true) "Simulation" else "HollyBike")
                .setSmallIcon(turnIcon(direction))
                .setContentIntent(intent)
                .setImportance(NotificationManager.IMPORTANCE_LOW)
                .build().extend(builder)
        } catch (_: RuntimeException) {
            // The phone's foreground notification must survive a host failure.
        }
    }

    private fun publicCard(open: PendingIntent, info: PublicGuidance, simple: Boolean): Notification.Builder {
        val status = when (info.signal) {
            Signal.OK -> R.string.ride_fix
            Signal.WEAK -> R.string.ride_weak
            Signal.LOST -> R.string.ride_lost
            Signal.SEARCHING -> R.string.ride_search
            null -> null
        }
        val maneuver = if (info.pending) R.string.ride_route else when (info.direction) {
            "straight" -> R.string.ride_forward
            "left", "bearLeft", "sharpLeft" -> R.string.ride_turn_left
            "right", "bearRight", "sharpRight" -> R.string.ride_turn_right
            "turnBack" -> R.string.ride_back
            "circle" -> R.string.ride_circle
            "finish" -> R.string.ride_arrival
            "merge" -> R.string.ride_merge
            "off" -> R.string.ride_off
            "wrong" -> R.string.ride_wrong
            "gps" -> status ?: R.string.ride_search
            else -> R.string.ride_guidance
        }
        val label = context.getString(maneuver)
        val title = info.distance?.let { "$it · $label" } ?: label
        val color = context.rideColor(false)
        return context.rideBuilder(CHANNEL, open, title, R.drawable.ic_stat_hollybike, guidance = true)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setColor(color)
            .apply {
                if (status != null && status != maneuver) setContentText(context.getString(status))
                if (info.direction == null && status == null) setContentText(context.getString(R.string.ride_unlock))
                if (info.direction != null && !simple) {
                    val arrow = if (info.pending) R.drawable.ic_guide_merge else turnIcon(info.direction)
                    setLargeIcon(Icon.createWithResource(context, arrow).setTint(color))
                }
            }
    }

    private fun action(label: Int, intent: PendingIntent): Notification.Action {
        val action = Notification.Action.Builder(null, context.getString(label), intent)
        if (Build.VERSION.SDK_INT >= 31 && label == R.string.ride_stop_guidance) {
            action.setAuthenticationRequired(true)
        }
        return action.build()
    }

    companion object {
        // Resource IDs let System UI tint the same vectors as the map, including
        // the status chip, without transferring bitmaps for every distance update.
        internal fun turnIcon(direction: String?) = when (direction) {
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

        const val CHANNEL = "ride_guidance"

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < 26) return
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            if (manager.getNotificationChannel(CHANNEL) != null) return
            // A visible default channel with no chime. Leave existing
            // channel choices intact, including a user-blocked channel.
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, context.getString(R.string.ride_guidance),
                    NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "Manœuvres, alertes et progression du trajet en cours"
                    setSound(null, null)
                    enableVibration(false)
                    setShowBadge(false)
                },
            )
        }
    }
}
