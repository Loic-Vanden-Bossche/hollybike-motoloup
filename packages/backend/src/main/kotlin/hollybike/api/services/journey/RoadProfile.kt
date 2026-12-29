package hollybike.api.services.journey

import hollybike.api.types.journey.Feature
import hollybike.api.types.journey.LineString
import hollybike.api.types.journey.MultiLineString
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import kotlin.math.*
import kotlin.time.Instant

/** Derived from the recorded line. No coordinates, sensor peaks or timestamps leave the analysis. */
@Serializable
internal data class RoadProfile(
    val left: Int?, val right: Int?, val hairpins: Int?, val sectors: List<Int>,
    val moving: Int?, val stopped: Int?, val pauses: Int?, val unknown: Int?,
)

private fun JsonArray?.number(index: Int) =
    (this?.getOrNull(index) as? JsonPrimitive)?.doubleOrNull?.takeIf { it.isFinite() }

private fun JsonArray?.time(index: Int) =
    (this?.getOrNull(index) as? JsonPrimitive)?.contentOrNull?.let { runCatching { Instant.parse(it).toEpochMilliseconds() }.getOrNull() }

internal fun Feature.roadProfile(): RoadProfile? {
    val interruptions = mutableSetOf<Int>()
    val line = when (val track = geometry) {
        is LineString -> track.coordinates
        is MultiLineString -> buildList {
            for (section in track.coordinates) {
                if (isNotEmpty()) interruptions.add(size)
                addAll(section)
            }
        }
        else -> return null
    }
    if (line.size < 2 || line.any { it.size < 2 || abs(it[0]) > 180 || abs(it[1]) > 90 }) return null
    val times = properties?.get("coordTimes") as? JsonArray
    val speeds = properties?.get("speed") as? JsonArray
    val accuracy = properties?.get("accuracyM") as? JsonArray
    val bends = Bends()
    var moving = 0.0
    var stationary = 0.0
    var interrupted = 0.0
    var stop = 0.0
    var pauses = 0
    var previous = times.time(0)
    var timed = previous != null
    var distance = 0.0
    var analysed = 0.0

    for (i in 1 until line.size) {
        val a = line[i - 1]
        val b = line[i]
        val delta = b[0] - a[0]
        val x = (delta - 360 * round(delta / 360)) * 111195 * cos(Math.toRadians((a[1] + b[1]) / 2))
        val y = (b[1] - a[1]) * 111195
        val length = hypot(x, y)
        if (i !in interruptions) distance += length
        val now = times.time(i)
        val dt = if (now != null && previous != null) (now - previous) / 1000.0 else null
        previous = now
        if (dt == null || dt < 0) timed = false
        val gap = i in interruptions || (dt != null && (dt !in 0.0..30.0 || length > 85 * dt)) ||
            (accuracy.number(i) ?: 0.0) > 35 || (accuracy.number(i - 1) ?: 0.0) > 35
        val speed = speeds.number(i)?.takeIf { it >= 0 } ?: dt?.takeIf { it > 0 }?.let { length / it }
        val still = speed != null && speed < 1.5
        if (!gap && still && dt != null) {
            stationary += dt
            if (stop < 60 && stop + dt >= 60) pauses++
            stop += dt
        } else {
            stop = 0.0
            if (dt != null && dt > 0) {
                if (gap) interrupted += dt else moving += dt
            }
        }
        // Never join two sides of a tunnel, a long stop or a sparse GPS jump.
        // The background tracker samples every five seconds, the ride screen every second.
        val sparse = length > 100 && (dt == null || dt > 6 || length > 150)
        if (gap || sparse || stop >= 10) {
            bends.breakLine()
        } else if (!still) {
            analysed += length
            bends.segment(x, y, length, distance - length)
        }
    }
    bends.breakLine()
    val covered = analysed.roundToInt() >= 200 && analysed >= distance * .75 && bends.samples >= analysed / 32
    val sectors = if (!covered) emptyList() else IntArray(12).also { bars ->
        for (at in bends.locations) bars[(at * bars.size / distance).toInt().coerceIn(bars.indices)]++
    }.toList()
    timed = timed && moving + stationary > 0
    return RoadProfile(
        bends.left.takeIf { covered }, bends.right.takeIf { covered }, bends.pins.takeIf { covered }, sectors,
        moving.roundToInt().takeIf { timed }, stationary.roundToInt().takeIf { timed },
        pauses.takeIf { timed }, interrupted.roundToInt().takeIf { timed },
    )
}

// Sample the smoothed GPS line every 20 m, independent of recording frequency.
// Merge successive bends in the same direction until a straight or a reversal.
private class Bends {
    var left = 0
    var right = 0
    var pins = 0
    var samples = 0
    val locations = mutableListOf<Double>()
    private var x = 0.0
    private var y = 0.0
    private var pending = 0.0
    private var heading: Double? = null
    private var angle = 0.0
    private var straight = 0
    private var last = 0.0

    fun segment(dx: Double, dy: Double, length: Double, start: Double) {
        var offset = 0.0
        while (offset < length) {
            val part = min(20.0 - pending, length - offset)
            x += dx * part / length
            y += dy * part / length
            offset += part
            pending += part
            if (pending >= 19.99999) {
                if (hypot(x, y) >= 10) {
                    sample(Math.toDegrees(atan2(y, x)), start + offset - 20)
                } else breakLine()
                x = 0.0
                y = 0.0
                pending = 0.0
            }
        }
    }

    private fun sample(next: Double, at: Double) {
        samples++
        val prev = heading
        heading = next
        if (prev == null) return
        val change = (next - prev + 540) % 360 - 180
        if (abs(change) < 5) {
            if (++straight >= 2) finish()
            return
        }
        if (change * angle < 0) finish()
        straight = 0
        angle += change
        last = at
    }

    private fun finish() {
        if (abs(angle) >= 35) {
            if (angle > 0) left++ else right++
            if (abs(angle) >= 135) pins++
            locations.add(last)
        }
        angle = 0.0
        straight = 0
    }

    fun breakLine() {
        finish()
        x = 0.0
        y = 0.0
        pending = 0.0
        heading = null
    }
}
