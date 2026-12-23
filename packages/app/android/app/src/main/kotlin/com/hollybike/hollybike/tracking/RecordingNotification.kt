package com.hollybike.hollybike.tracking

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.drawable.Icon
import android.os.Build
import android.os.SystemClock
import com.hollybike.hollybike.MainActivity
import com.hollybike.hollybike.R
import java.util.Locale
import kotlin.math.roundToInt

/** One card per recording, kept warm while guidance owns the foreground slot. */
internal class RecordingNotification(
    private val context: Context,
    private val eventId: Int? = null,
    private val localId: String? = null,
    private val personal: Boolean = false,
) {
    companion object {
        private const val CHANNEL = "tracking_channel"
        private const val FRESH_MS = 20_000L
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

    private val started = SystemClock.elapsedRealtime()
    private val open = launch(false)
    private val control = launch(true)
    private var distance: String? = null
    private var speed: Double? = null
    private var expiresAt = 0L
    private var approximate = false
    private var connected = false
    private var canFinish = false
    private var rendered: Content? = null
    val freshFor: Long get() = expiresAt - SystemClock.elapsedRealtime()

    private fun launch(change: Boolean): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        if (eventId != null) {
            intent.putExtra(TrackingForegroundService.EXTRA_TRACKING_EVENT_ID, eventId)
                .putExtra(TrackingForegroundService.EXTRA_AUTO_TERMINATE, change)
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
        val savedAt = (args["savedAt"] as? Number)?.toLong() ?: return
        val km = (args["distance"] as? Number)?.toDouble() ?: return
        if (!km.isFinite() || km < 0) return
        val age = System.currentTimeMillis() - savedAt
        val remaining = if (age in -2000L..FRESH_MS) FRESH_MS - age.coerceAtLeast(0) else 0L
        expiresAt = SystemClock.elapsedRealtime() + remaining
        distance = if (km < 1) {
            "${(km * 1000).roundToInt()} m"
        } else {
            String.format(Locale.FRANCE, "%.1f km", km)
        }
        speed = (args["speed"] as? Number)?.toDouble()?.takeIf { it in 0.0..540.0 }
        approximate = args["approximate"] == true
        connected = args["connected"] == true
        canFinish = args["canFinish"] == true
    }

    private data class Content(
        val title: String,
        val status: String,
        val detail: String,
        val warning: Boolean,
        val action: String?,
    )

    private fun content(): Content {
        val fresh = freshFor > 0
        val gps = when {
            distance == null -> "Recherche du GPS"
            !fresh -> "Signal GPS perdu"
            approximate -> "GPS imprécis"
            else -> null
        }
        val title = listOfNotNull(
            distance, gps ?: speed?.let { "${it.roundToInt()} km/h" },
        ).joinToString("  ·  ")
        val status = when {
            personal -> "Balade personnelle · Sans partage"
            eventId == null -> "Hors connexion · Sans partage"
            !fresh -> "Sortie du club · En attente du GPS"
            !connected -> "Tracé local · Reconnexion au groupe"
            else -> "Sortie du club · Partage en direct"
        }
        val detail = when {
            distance == null -> "Le tracé commencera au premier point GPS."
            personal -> "Votre tracé reste sur ce téléphone."
            eventId == null -> "Tracé sur ce téléphone jusqu’à la fin du trajet."
            else -> "Le tracé est aussi enregistré sur ce téléphone."
        }
        val action = when {
            eventId != null -> "Terminer mon trajet"
            !fresh || approximate || (speed ?: 6.0) > 5 -> null
            personal -> "Mettre en pause"
            canFinish -> "Terminer le trajet"
            else -> null
        }
        return Content(
            title, status, detail,
            warning = distance != null && (gps != null || eventId != null && !connected),
            action = action,
        )
    }

    /** Android ticks the stopwatch. Publishing requires a visible text or state change. */
    fun build(force: Boolean = false): Notification? {
        val data = content()
        if (!force && data == rendered) return null
        val dark = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
        val tint = when {
            data.warning -> if (dark) 0xffffb36f else 0xff9f3200
            else -> if (dark) 0xff61f4d0 else 0xff006857
        }.toInt()
        val redacted = base()
            .setContentTitle("Enregistrement GPS")
            .setContentText("Déverrouillez pour consulter votre trajet.")
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .build()
        val card = base()
            .setPublicVersion(redacted)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setColor(tint)
            .setLargeIcon(Icon.createWithResource(context, R.drawable.ic_track_moto))
            .setContentTitle(data.title)
            .setContentText(data.status)
            .setStyle(Notification.BigTextStyle().bigText("${data.status}\n${data.detail}"))
            .setWhen(System.currentTimeMillis() - (SystemClock.elapsedRealtime() - started))
            .setShowWhen(true)
            .setUsesChronometer(true)
        if (data.action != null) {
            val action = Notification.Action.Builder(null, data.action, control)
            if (Build.VERSION.SDK_INT >= 31) action.setAuthenticationRequired(true)
            card.addAction(action.build())
        }
        return card.build().also { rendered = data }
    }

    @Suppress("DEPRECATION")
    private fun base(): Notification.Builder {
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, CHANNEL)
        } else {
            Notification.Builder(context).setPriority(Notification.PRIORITY_LOW)
        }
        if (Build.VERSION.SDK_INT >= 31) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        return builder
            .setCategory(Notification.CATEGORY_SERVICE)
            .setSmallIcon(R.drawable.ic_stat_hollybike)
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
    }
}
