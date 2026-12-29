package hollybike.api.services.season

import hollybike.api.types.journey.calculateDistance
import kotlinx.serialization.Serializable
import kotlin.math.*

@Serializable internal data class Measure(
    val seconds: Int, val speed: Double, val ascent: Int?, val pause: Int?, val power: Int?,
)
@Serializable internal data class Portion(val from: Int, val to: Int, val first: Measure?, val second: Measure?)
@Serializable internal data class Climb(
    val first: SportRecord, val second: SportRecord, val sections: List<Portion>, val common: Int, val length: Int,
)

private class Track(points: List<SeasonSample>, val breaks: Set<Int>) : List<SeasonSample> by points

private fun RecordDetail.track(): Track {
    require(!record.indoor && record.activity.cycle() && record.selected)
    var previous: List<Double>? = null
    var distance = 0.0
    val breaks = mutableSetOf<Int>()
    val track = mutableListOf<SeasonSample>()
    for (s in samples) {
        if (s.lon == null || s.lat == null) {
            breaks.add(track.size)
            previous = null
            continue
        }
        val point = listOf(s.lon, s.lat)
        if (s.meters == null) {
            previous?.let { distance += calculateDistance(listOf(it, point)) }
        } else distance = max(distance, s.meters.toDouble())
        previous = point
        track.add(s.copy(meters = distance.roundToInt()))
    }
    require(track.size >= 2)
    return Track(track, breaks)
}

// Locate the second rider's passage near the exact position on the reference route.
// Search forwards only so later crossings of a hairpin cannot move the graph backwards.
private fun List<SeasonSample>.closest(ref: SeasonSample, from: Int): Int? {
    val lat = requireNotNull(ref.lat)
    val lon = requireNotNull(ref.lon)
    val scale = cos(Math.toRadians(lat))
    var best = 80.0 * 80
    var found: Int? = null
    for (i in from..lastIndex) {
        val dy = (this[i].lat!! - lat) * 111195
        if (dy !in -80.0..80.0) continue
        val dx = (this[i].lon!! - lon) * 111195 * scale
        val distance = dx * dx + dy * dy
        if (distance < best) {
            found = i
            best = distance
        }
    }
    return found
}

private fun Track.measure(start: Int?, end: Int?, target: Int): Measure? {
    if (start == null || end == null || start >= end) return null
    if ((start + 1..end).any { it in breaks }) return null
    val rows = subList(start, end + 1)
    val seconds = rows.last().seconds - rows.first().seconds
    val distance = rows.last().meters!! - rows.first().meters!!
    // Do not attribute data from a detour, GPS break or reversed climb to the same section.
    if (seconds <= 0 || distance.toDouble() !in (target * .55)..(target * 1.5)) return null
    var ascent = 0.0
    var pause = 0
    var gaps = false
    for (i in 1..rows.lastIndex) {
        val a = rows[i - 1]
        val b = rows[i]
        val dt = b.seconds - a.seconds
        if (dt < 0 || dt > 120 || (b.meters == a.meters && abs(b.lat!! - a.lat!!) > .001)) return null
        if (dt > 15) gaps = true
        if (a.altitude != null && b.altitude != null) ascent += max(b.altitude - a.altitude, 0.0)
        if (b.meters!! - a.meters!! <= dt * .35) pause += dt
    }
    val power = rows.mapNotNull { it.power }.takeIf { it.isNotEmpty() }?.average()?.roundToInt()
    return Measure(seconds, distance * 3.6 / seconds, ascent.roundToInt().takeIf { rows.all { it.altitude != null } },
        pause.takeUnless { gaps }, power)
}

internal fun comparePassages(first: RecordDetail, second: RecordDetail, from: Int?, to: Int?): Climb {
    require(first.record.key != second.record.key)
    val a = first.track()
    val b = second.track()
    val low = from ?: 0
    val high = to ?: a.last().meters!!
    require(low >= 0 && high > low && high - low in 100..5000000 && high <= a.last().meters!! + 100)
    val width = max(250, (high - low + 99) / 100)
    val cuts = (low until high step width).toMutableList()
    if (cuts.size > 1 && high - cuts.last() < 100) cuts.removeLast()
    cuts.add(high)
    var i = 0
    var j = 0
    val matched = cuts.map { meters ->
        while (i < a.lastIndex && abs(a[i + 1].meters!! - meters) <= abs(a[i].meters!! - meters)) i++
        val ref = i.takeIf { abs(a[it].meters!! - meters) <= 80 }
        val index = ref?.let { b.closest(a[it], j) }
        if (index != null) j = index
        ref to index
    }
    val sections = matched.zipWithNext().mapIndexed { index, (start, end) ->
        val distance = cuts[index + 1] - cuts[index]
        val reference = a.measure(start.first, end.first, distance)
        val other = if (reference == null) null else b.measure(start.second, end.second, distance)
        Portion(cuts[index] - low, cuts[index + 1] - low, reference, other)
    }
    return Climb(first.record, second.record, sections, sections.filter { it.first != null && it.second != null }
        .sumOf { it.to - it.from }, high - low)
}
