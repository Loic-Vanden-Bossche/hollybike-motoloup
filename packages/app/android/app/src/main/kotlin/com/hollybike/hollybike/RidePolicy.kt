package com.hollybike.hollybike

import kotlin.math.abs
import kotlin.math.roundToInt
import java.util.Locale

/** Session projections have no control over GPS or the journal. */
internal enum class RideLayout { SIMPLE, COCKPIT, STANDARD, PROGRESS, METRICS }

internal fun rideLayout(
    mode: String,
    sdk: Int,
    eligible: Boolean,
    guidance: Boolean,
    hasMetrics: Boolean,
    simple: Boolean = false,
    locked: Boolean = false,
): RideLayout = when {
    simple || mode == "minimal" -> RideLayout.SIMPLE
    locked -> if (eligible) RideLayout.STANDARD else RideLayout.SIMPLE
    mode == "cockpit" || mode == "auto" && !eligible ->
        if (sdk >= 24) RideLayout.COCKPIT else RideLayout.SIMPLE
    sdk >= 36 && guidance -> RideLayout.PROGRESS
    sdk >= 37 && hasMetrics -> RideLayout.METRICS
    else -> RideLayout.STANDARD
}

internal fun trackingChip(
    showDetails: Boolean, locked: Boolean, signal: Signal, useTimer: Boolean, meters: Double?,
): String? = when {
    !showDetails -> ""
    signal != Signal.OK -> "GPS"
    locked -> ""
    useTimer -> null
    else -> meters?.let { distanceText(it, compact = true) }?.takeIf { it.length <= 7 } ?: ""
}

internal const val ROUTE_MAX = 1000

internal fun milestones(raw: Any?, progress: Int?, discreet: Boolean): List<Int> {
    if (progress == null || discreet || raw !is List<*>) return emptyList()
    return raw.asSequence().take(32).filterIsInstance<Number>()
        .map { it.toDouble() }.filter { it > progress && it < ROUTE_MAX }
        .map { it.toInt() }.filter { it > progress }.distinct().sorted().take(5).toList()
}

internal fun Map<*, *>.number(key: String, min: Double, max: Double): Double? =
    (get(key) as? Number)?.toDouble()?.takeIf { it in min..max }

internal fun distanceText(meters: Double, compact: Boolean = false): String = when {
    meters < 1000 -> "${meters.roundToInt()} m"
    compact -> "${(meters / 1000).roundToInt()} km"
    else -> String.format(Locale.FRANCE, "%.1f km", meters / 1000)
}

/** Use the same precision as guideDistance() in the Flutter navigation panel. */
internal fun turnDistance(meters: Double): String = when {
    meters < 10 -> "< 10 m"
    meters < 1000 -> "${(meters / 10).roundToInt() * 10} m"
    else -> distanceText(meters, compact = meters >= 10000)
}

/** Only these values may be projected onto a public notification surface. */
internal data class PublicGuidance(
    val direction: String? = null,
    val signal: Signal? = null,
    val distance: String? = null,
    val pending: Boolean = false,
) {
    val chip: String get() = when {
        pending -> "Route"
        direction == "gps" -> "GPS"
        direction == "off" || direction == "wrong" -> "Écart"
        else -> distance.orEmpty()
    }

    companion object {
        private val turns = setOf(
            "straight", "left", "right", "bearLeft", "bearRight", "sharpLeft",
            "sharpRight", "turnBack", "circle", "merge",
        )
        private val directions = turns + setOf("gps", "off", "wrong", "finish")

        fun from(frame: Map<*, *>, showDetails: Boolean): PublicGuidance {
            if (!showDetails) return PublicGuidance()
            val signal = when (frame["gps"]) {
                "ok" -> Signal.OK
                "weak" -> Signal.WEAK
                "lost" -> Signal.LOST
                else -> Signal.SEARCHING
            }
            val direction = (frame["direction"] as? String)?.takeIf { it in directions }
            if (direction == "finish") return PublicGuidance(direction)
            if (signal == Signal.LOST || signal == Signal.SEARCHING) {
                return PublicGuidance("gps", signal)
            }
            val pending = frame["pending"] == true
            val distance = if (!pending && direction in turns) {
                frame.number("turnMeters", 0.0, 10000000.0)?.let(::turnDistance)
            } else null
            return PublicGuidance(direction, signal, distance, pending)
        }
    }
}

/** A wall-clock sample only sets freshness. Duration always runs from a monotonic anchor. */
internal class RideReadings {
    private var last = 0L
    private var expiresAt = 0L
    private var approximate = false
    private var speed: Double? = null
    private var altitude: Double? = null
    private var ascent: Double? = null
    private var average: Double? = null
    var started: Long? = null
        private set
    var meters: Double? = null
        private set
    var canFinish = false
        private set
    var connected = false
        private set

    fun freshFor(now: Long) = expiresAt - now
    fun signal(now: Long): Signal = when {
        meters == null -> Signal.SEARCHING
        freshFor(now) <= 0 -> Signal.LOST
        approximate -> Signal.WEAK
        else -> Signal.OK
    }
    fun stopped(now: Long) = signal(now) == Signal.OK && speed?.let { it <= 5 } == true

    fun read(args: Map<*, *>, now: Long, wall: Long): Boolean {
        val time = (args["savedAt"] as? Number)?.toLong() ?: return false
        val distance = args.number("distance", 0.0, 1000000.0) ?: return false
        if (time <= last || time > wall + 2000L) return false
        val age = (wall - time).coerceAtLeast(0)
        expiresAt = now + (20_000L - age).coerceAtLeast(0)
        last = time
        meters = distance * 1000
        approximate = args["approximate"] == true
        connected = args["connected"] == true
        canFinish = args["canFinish"] == true
        speed = args.number("speed", 0.0, 540.0)
        altitude = args.number("altitudeMeters", -1000.0, 12000.0)
        ascent = args.number("ascentMeters", 0.0, 1000000.0)
        average = args.number("averageKmh", 0.0, 540.0)
        args.number("durationMs", 0.0, 31536000000.0)?.let {
            val base = now - it.toLong() - age.coerceAtMost(20_000L)
            if (started == null || abs(started!! - base) > 2000) started = base
        }
        return true
    }

    fun metrics(selected: List<String>, now: Long): List<RideMetric> {
        val valid = signal(now) == Signal.OK
        val values = selected.distinct().mapNotNull { name ->
            when (name) {
                "distance" -> meters?.let { RideMetric(name, it) }
                "duration" -> started?.let { RideMetric(name, it.toDouble()) }
                "speed" -> speed?.takeIf { valid }?.let { RideMetric(name, it) }
                "altitude" -> altitude?.takeIf { valid }?.let { RideMetric(name, it) }
                "ascent" -> ascent?.let { RideMetric(name, it) }
                "average" -> average?.let { RideMetric(name, it) }
                else -> null
            }
        }.take(3)
        return values.ifEmpty { meters?.let { listOf(RideMetric("distance", it)) }.orEmpty() }
    }
}

internal enum class Signal { SEARCHING, LOST, WEAK, OK }

/** Duration is an elapsedRealtime base, never a periodically incremented counter. */
internal data class RideMetric(val name: String, val value: Double) {
    val unit: String get() = when (name) {
        "distance" -> if (value < 1000) "m" else "km"
        "duration" -> ""
        "speed", "average" -> "km/h"
        else -> "m"
    }
    val decimal get() = name == "distance" && value >= 1000
    val text: String get() = if (decimal) {
        String.format(Locale.FRANCE, "%.1f", value / 1000)
    } else value.roundToInt().toString()
}
