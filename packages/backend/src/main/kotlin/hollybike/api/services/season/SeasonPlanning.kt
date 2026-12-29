package hollybike.api.services.season

import hollybike.api.services.rider.PersonalRideConflict
import hollybike.api.services.rider.PersonalRideMissing
import hollybike.api.types.event.activities
import kotlin.math.abs

internal fun String.label(limit: Int = 100) = isNotBlank() && length <= limit && none(Char::isISOControl)
internal fun Long.validDate() = this in 946684800000L..4102444799999L
internal fun String.cycle() = this in activities && this != "moto"
internal fun String.cycleKey(activity: String) =
    activity.cycle() && startsWith("c:$activity:") && removePrefix("c:$activity:").label(60)

internal fun List<SeasonSample>.validateSamples(
    indoor: Boolean, duration: Int, limit: Int, strictDistance: Boolean = true,
) {
    require(size <= limit)
    var elapsed = 0
    var distance = 0
    for (s in this) {
        require(s.seconds in elapsed..duration)
        elapsed = s.seconds
        if (s.meters != null) {
            require(s.meters in (if (strictDistance) distance else 0)..5000000)
            distance = s.meters
        }
        require((s.lon == null) == (s.lat == null))
        if (s.lon != null) require(!indoor && s.lon in -180.0..180.0 && requireNotNull(s.lat) in -90.0..90.0)
        require(s.altitude == null || s.altitude in -2000.0..20000.0)
        require(s.cadence == null || s.cadence in 0..255)
        require(s.speed == null || s.speed in 0.0..550.0)
        require(s.power == null || s.power in -500..5000)
        require(s.heart == null || s.heart in 1..255)
    }
}

internal fun SeasonPlan.schedule(change: SeasonChange, outings: List<Outing>): SeasonPlan {
    if (change.action == "goal") {
        val goal = requireNotNull(change.goal)
        require(goal.name.label() && goal.date.validDate() && goal.days.isNotEmpty())
        require(goal.days.all { it in 1..7 } && goal.days.distinct() == goal.days)
        return copy(goal = goal)
    }
    val batch = if (change.action == "week") {
        requireNotNull(change.sessions).also { list -> require(list.size in 1..7 && list.all { it.id == 0 }) }
    } else listOf(requireNotNull(change.session))
    var counter = next
    val entries = sessions.toMutableList()
    for (s in batch) {
        require(s.activity.cycle() && s.start.validDate() && s.name.label())
        require(s.kind in setOf("distance", "ascent", "endurance", "technique"))
        require(s.target == null || s.target in 1..5000000)
        require(s.blocks.size in 1..24 && s.blocks.all {
            it.name.label(60) && it.repeat in 1..20 && when (it.unit) {
                "seconds" -> it.target in 1..604800
                "meters" -> it.target in 1..5000000
                else -> false
            }
        } && s.blocks.sumOf { it.repeat } <= 120)
        if (s.id != 0) {
            val original = entries.find { it.id == s.id } ?: throw PersonalRideMissing()
            if (original.result != null) throw PersonalRideConflict()
            entries.remove(original)
        }
        val start = if (s.event == null) s.start else {
            if (entries.any { it.event == s.event }) throw PersonalRideConflict()
            outings.find { it.id == s.event }?.start ?: throw PersonalRideMissing()
        }
        val candidate = s.copy(id = if (s.id == 0) counter++ else s.id, start = start, result = null, feeling = null)
        if (entries.any { it.start == start && it.activity == s.activity && it.name == s.name && it.blocks == s.blocks }) {
            throw PersonalRideConflict()
        }
        entries.add(candidate)
    }
    require(entries.size <= 2000)
    return copy(next = counter, sessions = entries.sortedBy { it.start })
}

internal fun SessionResult.validate(session: TrainingSession) {
    require(start.validDate() && seconds in 0..604800 && (meters == null || meters in 0..5000000))
    require(!declared || indoor && meters != null)
    require(bike == null || bike.cycleKey(session.activity))
    require(load in 0.0..150.0 && laps.size <= 256)
    for (lap in laps) {
        val block = requireNotNull(session.blocks.getOrNull(lap.block))
        require(lap.repeat in 0 until block.repeat && lap.state in setOf("done", "partial", "skip"))
        require(lap.seconds in 0..seconds && (lap.meters == null || lap.meters in 0..5000000))
    }
    samples.validateSamples(indoor, seconds, 7200)
}

internal fun TrainingSession.completed(): SportRecord? = result?.let { r ->
    SportRecord("t:$id", name, activity, r.start, r.seconds, r.meters, r.indoor, r.declared, r.bike,
        r.electric, r.load, source = "training", session = id)
}

// The phone may have recorded the same workout both as a GPS log and as a guided session.
// Preserve the original records and mark only one source as counting for mileage.
private fun SportRecord.sameWorkout(other: SportRecord): Boolean {
    if (indoor || other.indoor || activity != other.activity || abs(start - other.start) > 900000L) return false
    val duration = seconds ?: return false
    val another = other.seconds ?: return false
    if (duration < 1 || another < 1) return false
    val overlap = minOf(start + duration * 1000L, other.start + another * 1000L) - maxOf(start, other.start)
    return overlap >= .80 * minOf(duration, another) * 1000
}

internal fun SeasonPlan.records(phone: List<SportRecord>): List<SportRecord> {
    val guided = sessions.mapNotNull { it.completed() }
    val excluded = imports.mapNotNull { it.replaces }.toHashSet()
    val fromDevice = imports.map { it.record }
    val originals = phone.map { r ->
        val linked = guided.firstOrNull { it.sameWorkout(r) }
        if (linked == null) r else r.copy(selected = false, session = linked.session)
    }
    return (originals + guided + fromDevice).map { if (it.key in excluded) it.copy(selected = false) else it }
        .sortedByDescending { it.start }
}
