package com.hollybike.hollybike

import android.annotation.TargetApi
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.res.Configuration
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.view.View
import android.widget.RemoteViews
import kotlin.math.roundToInt

internal val Context.rideNight get() =
    (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES

internal val Context.rideLocked get() = try {
    val keyguard = getSystemService(KeyguardManager::class.java)
    keyguard == null || keyguard.isKeyguardLocked || keyguard.isDeviceLocked ||
        getSystemService(PowerManager::class.java)?.isInteractive != true
} catch (_: RuntimeException) {
    true
}

internal fun Context.rideColor(warning: Boolean): Int = when {
    warning -> if (rideNight) 0xffffb36f else 0xff9f3200
    else -> if (rideNight) 0xff61f4d0 else 0xff006857
}.toInt()

internal fun Context.promotionAllowed(channel: String, prefs: RidePreferences, allowed: () -> Boolean): Boolean {
    if (Build.VERSION.SDK_INT < 36 || !prefs.promote ||
        prefs.mode !in listOf("auto", "live") || !allowed() || !RideSettings.canPromote(this)) return false
    return try {
        val manager = getSystemService(NotificationManager::class.java)
        (manager?.getNotificationChannel(channel)?.importance ?: 0) > NotificationManager.IMPORTANCE_MIN
    } catch (_: RuntimeException) {
        false
    }
}

@Suppress("DEPRECATION")
internal fun Context.rideBuilder(
    channel: String, open: PendingIntent, title: String, icon: Int, guidance: Boolean = false,
): Notification.Builder {
    val builder = if (Build.VERSION.SDK_INT >= 26) {
        Notification.Builder(this, channel)
    } else {
        Notification.Builder(this).setPriority(Notification.PRIORITY_LOW)
    }
    if (Build.VERSION.SDK_INT >= 31) {
        builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
    }
    return builder
        .setCategory(if (guidance && Build.VERSION.SDK_INT >= 28) Notification.CATEGORY_NAVIGATION
            else Notification.CATEGORY_SERVICE)
        .setSmallIcon(icon)
        .setContentTitle(title)
        .setContentIntent(open)
        .setOngoing(true)
        .setOnlyAlertOnce(true)
        .setShowWhen(false)
}

internal fun Notification.Builder.finishRide(
    layout: RideLayout, promote: Boolean, chip: String?, dismiss: PendingIntent?,
    fallback: (() -> Notification?)? = null,
): Notification {
    if (dismiss != null) setDeleteIntent(dismiss)
    if (Build.VERSION.SDK_INT < 36 || !promote ||
        layout == RideLayout.COCKPIT || layout == RideLayout.SIMPLE) return build()
    if (chip != null) setShortCriticalText(chip.takeIf { it.length <= 7 } ?: "")
    // The setter requires 36.1. The request extra also works on 36.0.
    addExtras(Bundle().apply { putBoolean(Notification.EXTRA_REQUEST_PROMOTED_ONGOING, true) })
    val candidate = build()
    if (!candidate.hasPromotableCharacteristics()) {
        fallback?.invoke()?.let { return it }
        candidate.extras.remove(Notification.EXTRA_REQUEST_PROMOTED_ONGOING)
    }
    return candidate
}

internal fun RideMetric.label(context: Context): String = context.getString(when (name) {
    "duration" -> R.string.ride_time
    "speed" -> R.string.ride_speed
    "average" -> R.string.ride_average
    "ascent" -> R.string.ride_ascent
    "altitude" -> R.string.ride_altitude
    else -> R.string.ride_distance
})

@TargetApi(37)
internal object NativeMetrics {
    fun apply(
        builder: Notification.Builder,
        context: Context,
        metrics: List<RideMetric>,
        critical: String?,
    ) {
        val style = Notification.MetricStyle()
        for (metric in metrics) {
            val value = when {
                // A recovered recording may be older than this boot.
                metric.name == "duration" && metric.value < 0 -> Notification.Metric.TimeDifference.forStopwatch(
                    java.time.Instant.now().minusMillis(android.os.SystemClock.elapsedRealtime() - metric.value.toLong()),
                    Notification.Metric.TimeDifference.FORMAT_CHRONOMETER,
                )
                metric.name == "duration" -> Notification.Metric.TimeDifference.forStopwatch(
                    metric.value.toLong(), Notification.Metric.TimeDifference.FORMAT_CHRONOMETER,
                )
                metric.decimal -> Notification.Metric.FixedFloat(
                    (metric.value / 1000).toFloat(), metric.unit, 1, 1,
                )
                else -> Notification.Metric.FixedInt(metric.value.roundToInt(), metric.unit)
            }
            style.addMetric(Notification.Metric(value, metric.label(context)))
        }
        val index = metrics.indexOfFirst { it.name == critical }
        style.setCriticalMetric(if (index < 0) Notification.MetricStyle.METRIC_INDEX_NONE else index)
        builder.setStyle(style)
    }
}

@TargetApi(36)
internal object NativeProgress {
    fun apply(
        builder: Notification.Builder, context: Context, color: Int, progress: Int?,
        points: List<Int>, linking: Boolean,
    ) {
        val style = Notification.ProgressStyle()
        if (progress == null) {
            style.setProgressIndeterminate(true)
        } else {
            var previous = 0
            for (end in points + ROUTE_MAX) {
                style.addProgressSegment(Notification.ProgressStyle.Segment(end - previous).setColor(color))
                if (end < ROUTE_MAX) style.addProgressPoint(Notification.ProgressStyle.Point(end).setColor(color))
                previous = end
            }
            val endIcon = if (linking) R.drawable.ic_guide_merge else R.drawable.ic_guide_finish
            style.setProgress(progress)
                .setProgressStartIcon(Icon.createWithResource(context, R.drawable.ic_guide_gps))
                .setProgressTrackerIcon(Icon.createWithResource(context, R.drawable.ic_track_moto))
                .setProgressEndIcon(Icon.createWithResource(context, endIcon))
        }
        builder.setStyle(style)
    }
}

@TargetApi(24)
internal class RideCockpit(private val context: Context, private val guidance: Boolean) {
    private val compact = RemoteViews(context.packageName,
        if (guidance) R.layout.ride_navigation_compact else R.layout.ride_tracking_compact)
    private val expanded = RemoteViews(context.packageName,
        if (guidance) R.layout.ride_navigation_expanded else R.layout.ride_tracking_expanded)
    private val large = context.resources.configuration.fontScale > 1.3f

    private fun RemoteViews.line(id: Int, value: String?) {
        setViewVisibility(id, if (value.isNullOrBlank()) View.GONE else View.VISIBLE)
        setTextViewText(id, value.orEmpty())
    }

    private fun RemoteViews.timer(base: Long?) {
        setViewVisibility(R.id.ride_timer, if (base == null) View.GONE else View.VISIBLE)
        if (base != null) setChronometer(R.id.ride_timer, base, null, true)
    }

    fun tracking(
        title: String, line: String?, status: String?, metrics: List<RideMetric>,
    ) {
        val timer = metrics.firstOrNull { it.name == "duration" }?.value?.toLong()
        compact.timer(if (large && line != null) null else timer)
        compact.line(R.id.ride_title, title)
        compact.line(R.id.ride_line, if (large) null else line)
        expanded.line(R.id.ride_title, title)
        expanded.line(R.id.ride_line, status)
        expanded.removeAllViews(R.id.ride_metrics)
        for (metric in metrics.take(if (large) 2 else 3)) {
            val tile = RemoteViews(context.packageName, R.layout.ride_metric)
            tile.line(R.id.ride_line, listOf(metric.label(context), metric.unit)
                .filter { it.isNotBlank() }.joinToString(" · "))
            if (metric.name == "duration") {
                tile.line(R.id.ride_title, null)
                tile.timer(metric.value.toLong())
            } else {
                tile.line(R.id.ride_title, metric.text)
            }
            expanded.addView(R.id.ride_metrics, tile)
        }
    }

    fun navigation(
        title: String, arrow: Icon, detail: String?, summary: String?, secondary: String?,
        progress: Int?, loading: Boolean,
    ) {
        for (view in listOf(compact, expanded)) {
            view.setImageViewIcon(R.id.ride_arrow, arrow)
            view.line(R.id.ride_title, title)
        }
        compact.line(R.id.ride_line, if (large) null else detail ?: summary)
        expanded.line(R.id.ride_line, detail)
        expanded.line(R.id.ride_route_info, summary)
        expanded.line(R.id.ride_secondary, if (large) null else secondary)
        expanded.setViewVisibility(R.id.ride_progress,
            if (progress != null || loading) View.VISIBLE else View.GONE)
        expanded.setProgressBar(R.id.ride_progress, ROUTE_MAX, progress ?: 0, progress == null)
    }

    fun apply(builder: Notification.Builder, charts: RideCharts?) {
        val trace = if (large) null else charts?.trace
        val profile = if (large) null else charts?.elevation
        expanded.setViewVisibility(R.id.ride_trace_panel, if (trace == null) View.GONE else View.VISIBLE)
        expanded.setViewVisibility(R.id.ride_elevation_panel, if (profile == null) View.GONE else View.VISIBLE)
        if (trace != null) {
            val label = context.getString(if (guidance) R.string.ride_plan else R.string.ride_trace)
            expanded.line(R.id.ride_trace_label, label)
            expanded.setImageViewBitmap(R.id.ride_trace, trace)
            expanded.setContentDescription(R.id.ride_trace, label)
        }
        if (profile != null) {
            val label = context.getString(R.string.ride_profile, charts?.altitude)
            expanded.line(R.id.ride_elevation_label, label)
            expanded.setImageViewBitmap(R.id.ride_elevation, profile)
            expanded.setContentDescription(R.id.ride_elevation, label)
        }
        builder.setStyle(Notification.DecoratedCustomViewStyle())
            .setCustomContentView(compact)
            .setCustomBigContentView(expanded)
    }
}
