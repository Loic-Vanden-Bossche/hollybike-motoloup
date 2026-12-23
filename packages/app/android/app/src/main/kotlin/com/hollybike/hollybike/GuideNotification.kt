package com.hollybike.hollybike

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.res.Configuration
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle

/** One silent Android card for the current guidance session. */
internal class GuideNotification(private val context: Context) {
    private val manager = checkNotNull(context.getSystemService(NotificationManager::class.java))

    init {
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(CHANNEL, "Guidage moto", NotificationManager.IMPORTANCE_LOW)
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

    fun build(
        frame: Map<*, *>,
        open: PendingIntent,
        voice: PendingIntent,
        repeat: PendingIntent,
        end: PendingIntent,
    ): Notification {
        fun text(key: String) = (frame[key] as? String)?.trim()?.takeIf { it.isNotEmpty() }
        val title = text("title") ?: "Recherche du GPS"
        val alert = text("alert")
        val direction = text("direction")
        // The projection has already removed private road names. Keep the
        // following turn and the warning for approximate GPX directions.
        val detail = text("detail")?.takeUnless { it == "Sur le parcours" }
        val summary = text("summary")
        val distance = text("chip")?.takeIf { it.length <= 7 }
        val progress = (frame["progress"] as? Number)?.toInt()?.coerceIn(0, MAX_PROGRESS)
        val turn = turnIcon(direction)
        val linking = frame["link"] == true
        val mode = if (linking) "Liaison" else "Guidage moto"
        val status = if (frame["recording"] == true) "$mode · Tracé actif" else mode
        val dark = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
        val color = when {
            frame["urgent"] == true -> if (dark) 0xffffb36f else 0xff9f3200
            else -> if (dark) 0xff61f4d0 else 0xff006857
        }.toInt()

        // The title and alert only contain the manoeuvre and anonymous hazard.
        // Never put road names, trip details or the group in the public version.
        val redacted = base(open, title, turn, color)
            .setSubText(status)
            .setContentText(alert ?: "Guidage en cours")
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .build()
        val card = base(open, title, turn, color)
            .setPublicVersion(redacted)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setSubText(status)
            .addAction(action(if (frame["voice"] == true) "Couper le son" else "Activer le son", voice))
            .addAction(action("Répéter", repeat))
            .addAction(action("Fin du guidage", end))

        val lines = listOfNotNull(alert, text("audioIssue"), detail, summary)
        val body = lines.joinToString("\n")
        card.setContentText(lines.joinToString(" · "))
        if (Build.VERSION.SDK_INT >= 36) {
            if (distance != null) card.setShortCriticalText(distance)
            if (manager.canPostPromotedNotifications()) {
                // The setter was added in 36.1. The inline extra is safe on 36.0.
                card.addExtras(Bundle().apply {
                    putBoolean(Notification.EXTRA_REQUEST_PROMOTED_ONGOING, true)
                })
            }
        }
        if (Build.VERSION.SDK_INT >= 36 && progress != null) {
            card.setContentText(body)
            val endIcon = if (linking) R.drawable.ic_guide_merge else R.drawable.ic_guide_finish
            val style = Notification.ProgressStyle()
                .addProgressSegment(Notification.ProgressStyle.Segment(MAX_PROGRESS).setColor(color))
                .setProgress(progress)
                .setProgressTrackerIcon(Icon.createWithResource(context, R.drawable.ic_stat_hollybike))
                .setProgressEndIcon(Icon.createWithResource(context, endIcon))
            if (!linking && frame["private"] == false) {
                (frame["stops"] as? List<*>)?.take(5)?.forEach {
                    val at = (it as? Number)?.toInt() ?: return@forEach
                    if (at in (progress + 1) until MAX_PROGRESS) {
                        style.addProgressPoint(Notification.ProgressStyle.Point(at).setColor(color))
                    }
                }
            }
            card.setStyle(style)
        } else {
            if (progress != null) card.setProgress(MAX_PROGRESS, progress, false)
            if (body.isNotEmpty()) card.setStyle(Notification.BigTextStyle().bigText(body))
        }
        return card.build()
    }

    @Suppress("DEPRECATION")
    private fun base(open: PendingIntent, title: String, turn: Int, color: Int): Notification.Builder {
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, CHANNEL)
        } else {
            Notification.Builder(context).setPriority(Notification.PRIORITY_LOW)
        }
        if (Build.VERSION.SDK_INT >= 31) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        val category = if (Build.VERSION.SDK_INT >= 28) {
            Notification.CATEGORY_NAVIGATION
        } else {
            Notification.CATEGORY_SERVICE
        }
        return builder
            .setCategory(category)
            .setSmallIcon(turn)
            .setLargeIcon(Icon.createWithResource(context, turn).setTint(color))
            .setColor(color)
            .setContentTitle(title)
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
    }

    private fun action(label: String, intent: PendingIntent) =
        Notification.Action.Builder(null, label, intent).build()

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
        const val MAX_PROGRESS = 1000
    }
}
