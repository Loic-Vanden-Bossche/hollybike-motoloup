package hollybike.api.services.voyage

import hollybike.api.services.workshop.speedFor
import hollybike.api.types.event.activities
import hollybike.api.types.journey.calculateDistance
import kotlinx.serialization.Serializable
import kotlin.math.*

@Serializable
internal data class Split(
    val points: List<List<Double>> = emptyList(), val count: Int, val activity: String, val minutes: Int,
    val load: Double = 0.0, val range: Int? = null, val stops: List<Int> = emptyList(),
)

@Serializable
internal data class Stage(
    val day: Int, val step: Int?, val start: Int, val end: Int, val meters: Int, val ascent: Int?,
    val minutes: Int, val overTime: Boolean, val overRange: Boolean,
    val changes: List<String>, val line: List<List<Double>>,
)

@Serializable
internal data class Proposal(val stages: List<Stage>)

private data class Mark(
    val xy: List<Double>, val distance: Double, val elapsed: Double, val ascent: Double, val work: Double,
)

// Interpolate a stop between GPS fixes. A sparse GPX may have fewer points than days.
private fun List<Mark>.at(value: Double, axis: (Mark) -> Double): Mark {
    val index = binarySearchBy(value, selector = axis)
    if (index >= 0) return this[index]
    val next = -index - 1
    if (next == 0) return first()
    if (next > lastIndex) return last()
    val a = this[next - 1]
    val b = this[next]
    val ratio = (value - axis(a)) / (axis(b) - axis(a))
    fun mix(start: Double, end: Double) = start + ratio * (end - start)
    var lon = mix(a.xy[0], b.xy[0])
    if (abs(b.xy[0] - a.xy[0]) > 180) {
        lon = mix(a.xy[0], b.xy[0] + if (a.xy[0] > 0) 360 else -360)
        lon = (lon + 540) % 360 - 180
    }
    return Mark(listOf(lon, mix(a.xy[1], b.xy[1])), mix(a.distance, b.distance),
        mix(a.elapsed, b.elapsed), mix(a.ascent, b.ascent), mix(a.work, b.work))
}

internal fun Split.distribute(access: VoyageAccess? = null, step: Int? = null): Proposal {
    require(count in 1..60 && activity in activities && minutes in 10..1440 && load in 0.0..150.0)
    require(range == null || range in 1..5_000_000)
    require(points.size in 2..(if (access == null) 30000 else 100000))
    require(points.all { p ->
        p.size >= 2 && (access != null || p.size <= 3) && p[0] in -180.0..180.0 && p[1] in -90.0..90.0 &&
            (p.size == 2 || p[2] in -600.0..9000.0)
    })
    val measured = points.all { it.size >= 3 }
    val marks = mutableListOf(Mark(points.first().take(2), 0.0, 0.0, 0.0, 0.0))
    val speed = speedFor(activity)
    for (i in 1..points.lastIndex) {
        val d = calculateDistance(listOf(points[i - 1], points[i]))
        if (d < .001) continue
        val last = marks.last()
        require(last.distance + d <= 5_000_000)
        val climb = if (measured) max(0.0, points[i][2] - points[i - 1][2]) else 0.0
        val penalty = if (activity == "moto") 0.0 else (climb / 10 + load * d / 100000)
        val duration = d * .06 / speed + penalty
        // The binding constraint can change from range on the flat to time on a climb.
        val cost = max(duration / minutes, range?.let { d / it } ?: 0.0)
        marks += Mark(points[i].take(2), last.distance + d, last.elapsed + duration, last.ascent + climb, last.work + cost)
    }
    val total = marks.last().distance.roundToInt()
    require(total >= count && (stops.isEmpty() || stops.size == count - 1))
    val cuts = if (stops.isNotEmpty()) stops else buildList {
        var previous = 0
        for (i in 1 until count) {
            val m = marks.at(marks.last().work * i / count) { it.work }
            previous = m.distance.roundToInt().coerceIn(previous + 1, total - count + i)
            add(previous)
        }
    }
    val bounds = listOf(0) + cuts + total
    require(bounds.zipWithNext().all { (a, b) -> b > a })
    val edges = bounds.map { x -> marks.at(x.toDouble()) { it.distance } }.toMutableList()
    edges[edges.lastIndex] = marks.last()
    val days = edges.zipWithNext().mapIndexed { i, (a, b) ->
        val start = bounds[i]
        val end = bounds[i + 1]
        val duration = ceil(b.elapsed - a.elapsed).toInt().coerceAtLeast(1)
        val day = access?.days?.get(i)
        val previous = access?.stages?.find { it.day == day?.id }
        val changed = previous == null || previous.start != start || previous.end != end || previous.step != step
        val affected = if (day == null || !changed) emptyList() else {
            day.bookings.map { it.name } + access.services.filter {
                it.day == day.id && (it.kind == "meal" || it.kind == "stay" || !it.booking.isNullOrBlank())
            }.map { it.name } + access.plan.lodgings.filter { it.day == day.id }.map { it.name }
        }
        val path = marks.filter { it.distance > a.distance && it.distance < b.distance }
        val stride = ceil(path.size / 300.0).toInt().coerceAtLeast(1)
        val line = listOf(a.xy) + path.filterIndexed { k, _ -> k % stride == 0 }.map { it.xy } + listOf(b.xy)
        val available = day?.let { min(minutes.toLong(), (it.finish - it.start) / 60000) } ?: minutes.toLong()
        Stage(day?.id ?: (i + 1), step, start, end, end - start,
            if (measured) (b.ascent - a.ascent).roundToInt() else null,
            duration, duration > available, range != null && end - start > range, affected.distinct(), line)
    }
    return Proposal(days)
}

@Serializable
internal data class Departure(val name: String, val start: Long, val minutes: Int, val pause: Int, val offset: Int)

@Serializable
internal data class Timing(
    val id: Int, val name: String, val start: Long, val limit: Long, val arrival: Long,
    val offset: Int, val endOffset: Int, val margin: Int, val affected: List<String>, val steps: List<Departure>,
)

@Serializable
internal data class Timings(val plans: List<Timing>)

internal fun VoyageAccess.clock(c: VoyageChange): Timings {
    val ticket = service(c.id)
    require(ticket.kind in setOf("train", "ferry") && c.margin in 0..1440)
    val day = day(ticket.day)
    val requested = c.limit ?: ticket.start
    require(requested in (day.start - 86400000L)..(day.finish + 86400000L))
    val schedule = services.filter { it.day == day.id }
    val earlier = schedule.filter {
        it.start < ticket.start && it.kind != "stay" && !(it.kind == ticket.kind && it.destination == ticket.destination)
    }
    val options = schedule.filter { it.kind == ticket.kind && it.destination == ticket.destination && it.id != ticket.id }
        .sortedBy { abs(it.start - requested) }.take(2)
    return Timings((listOf(ticket) + options).map { option ->
        val limit = if (ticket == option) requested else option.start
        var latest = limit - c.margin * 60000L
        val affected = mutableSetOf<String>()
        val steps = earlier.asReversed().map { s ->
            val duration = ceil((s.end - s.start) / 60000.0).toInt()
            latest -= (duration + s.pause) * 60000L
            if (latest < s.start && (!s.booking.isNullOrBlank() || s.kind == "meal")) affected += s.name
            Departure(s.name, latest, duration, s.pause, s.offset)
        }.asReversed()
        val arrival = limit + option.end - option.start
        if (option != ticket || limit != ticket.start) {
            affected += ticket.name
            day.bookings.filter { it.confirmed || it.at != null }.forEach { affected += it.name }
            schedule.filter { it.start >= ticket.end && it.start < arrival && !it.booking.isNullOrBlank() }
                .forEach { affected += it.name }
        }
        val margin = floor((latest - day.start) / 60000.0).toInt()
        Timing(option.id, option.name, latest, limit, arrival, option.offset, option.endOffset,
            margin, affected.toList(), steps)
    })
}
