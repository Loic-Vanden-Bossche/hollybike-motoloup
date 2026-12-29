package hollybike.api.services.season

import hollybike.api.services.rider.PersonalRideConflict
import hollybike.api.services.rider.PersonalRideMissing
import kotlinx.serialization.json.*
import kotlin.math.roundToInt

internal fun SeasonPlan.equipment(motorcycles: List<SeasonBike>, records: List<SportRecord>): List<SeasonBike> {
    val result = (motorcycles + bikes).associateBy { it.key }.toMutableMap()
    for (record in records) {
        val key = record.bike ?: continue
        if (!key.cycleKey(record.activity)) continue
        result.putIfAbsent(key, SeasonBike(key, key.substringAfter(':').substringAfter(':'), record.activity, record.electric))
    }
    return result.values.toList()
}

internal fun SeasonPlan.setCycle(profile: SeasonBike): SeasonPlan {
    require(profile.key.cycleKey(profile.activity) && profile.key == "c:${profile.activity}:${profile.name}")
    require(profile.capacity == null || profile.capacity in 1.0..5000.0)
    require(profile.estimate == null || profile.estimate in 0.01..500.0)
    val updated = bikes.filterNot { it.key == profile.key } + profile
    require(updated.size <= 150)
    return copy(bikes = updated)
}

private val partKinds = setOf("chain", "tire", "wheel", "pad", "battery", "other")

internal fun SeasonPlan.parts(change: SeasonChange, available: List<SeasonBike>): SeasonPlan {
    val at = requireNotNull(change.at)
    require(at.validDate())
    fun selected(): String {
        val key = (change.bike as? JsonPrimitive)?.contentOrNull
        return available.firstOrNull { it.key == key }?.key ?: throw PersonalRideMissing()
    }
    if (change.action == "part") {
        val bike = selected()
        val kind = requireNotNull(change.kind)
        val name = requireNotNull(change.name)
        require(components.size < 500 && kind in partKinds && name.label())
        require(change.limitHours == null || change.limitHours in 1..1000000)
        require(change.limitMeters == null || change.limitMeters in 1..2000000000)
        val part = Component(next, name, kind, bike, at, change.limitMeters, change.limitHours,
            moves = listOf(Placement(bike, at)))
        return copy(components = components + part, next = next + 1)
    }
    val part = components.find { it.id == change.id } ?: throw PersonalRideMissing()
    if (part.retired) throw PersonalRideConflict()
    require(at >= part.moves.first().at)
    val updated = when (change.action) {
        "move" -> {
            if (change.from != part.bike) throw PersonalRideConflict()
            val bike = selected()
            require(at > part.since && bike != part.bike && part.moves.size < 1000)
            part.copy(bike = bike, since = at, moves = part.moves + Placement(bike, at))
        }
        "retire" -> {
            require(at > part.since && part.services.none { it.at > at })
            part.copy(retired = true, until = at)
        }
        "service" -> {
            val text = requireNotNull(change.text)
            require(part.services.size < 500 && text.label(600))
            require(change.cost == null || change.cost in 0..100000000)
            require(change.invoice.isNullOrEmpty() || change.invoice.label(120))
            part.copy(services = (part.services + Service(at, text, change.cost, change.invoice)).sortedBy { it.at })
        }
        else -> throw IllegalArgumentException()
    }
    return copy(components = components.map { if (it.id == part.id) updated else it })
}

// Ownership intervals are half-open. Exactly one mount can receive a recording,
// including at a transfer boundary and when a wheel returns to its first bike.
internal fun Component.count(records: List<SportRecord>): Component {
    var distance = 0L
    var duration = 0L
    for (record in records) {
        if (!record.selected || record.bike == null || until != null && record.start >= until) continue
        val index = moves.binarySearchBy(record.start) { it.at }
        val installed = moves.getOrNull(if (index >= 0) index else -index - 2)
        if (installed?.bike != record.bike) continue
        distance += record.meters ?: 0
        duration += record.seconds ?: 0
    }
    return copy(meters = distance, seconds = duration)
}

internal fun SeasonPlan.reading(change: SeasonChange, available: List<SeasonBike>): SeasonPlan {
    if (change.action == "removeReading") {
        if (readings.none { it.id == change.id }) throw PersonalRideMissing()
        return copy(readings = readings.filterNot { it.id == change.id })
    }
    val entry = requireNotNull(change.reading)
    val mount = available.firstOrNull { it.key == entry.bike } ?: throw PersonalRideMissing()
    require(entry.at.validDate() && entry.id == 0 && readings.size < 5000 && entry.cost in 0..100000000)
    require(entry.odometer in 0.0..10000000.0 && (entry.forecast == null || entry.forecast in 0.0..50000.0))
    if (mount.activity == "moto") {
        require(requireNotNull(entry.amount) in 0.001..500.0 && entry.before == null && entry.after == null)
    } else {
        require(mount.electric && (entry.amount == null || entry.amount in 0.01..5000.0))
        val before = requireNotNull(entry.before)
        require(before in 0..99 && requireNotNull(entry.after) in (before + 1)..100)
    }
    val previous = readings.lastOrNull { it.bike == entry.bike }
    require(previous == null || entry.at > previous.at && entry.odometer >= previous.odometer)
    return copy(readings = readings + entry.copy(id = next), next = next + 1)
}

internal fun SeasonBike.observed(readings: List<Reading>, records: List<SportRecord>): Consumption {
    val entries = readings.filter { it.bike == key }
    val base = Consumption(key, entries.sumOf { it.cost.toLong() })
    if (entries.size < 2) return base
    val motorcycle = activity == "moto"
    // A partial refill contributes to spending immediately but cannot close a tank interval.
    val indices = entries.indices.filter { !motorcycle || entries[it].full }
    if (indices.size < 2) return base
    val costs = mutableListOf<TripCost>()
    var latest = base
    for ((start, end) in indices.zipWithNext()) {
        val a = entries[start]
        val b = entries[end]
        val km = b.odometer - a.odometer
        if (km <= 0.0) continue
        val refills = entries.subList(start + 1, end + 1)
        val used = if (motorcycle) {
            refills.sumOf { requireNotNull(it.amount) }
        } else {
            // Use the metered Wh and the change in charge. A missing amount is
            // not inferred from a nominal battery capacity or stored as zero.
            val wh = b.amount ?: continue
            val change = requireNotNull(b.after) - requireNotNull(b.before)
            val depletion = requireNotNull(a.after) - b.before
            if (depletion <= 0) continue
            wh * depletion / change
        }
        val rate = used / km * (if (motorcycle) 100 else 1)
        val distance = capacity?.let { it * km / used }
        val total = refills.sumOf { it.cost.toLong() }
        val price = if (motorcycle) total.toDouble() else total * used / requireNotNull(b.amount)
        // Do not assign unseen odometer distance to a recorded ride.
        val rides = records.filter { it.selected && it.bike == key && it.start in a.at until b.at && (it.meters ?: 0) > 0 }
        if (rides.sumOf { it.meters!!.toLong() } <= km * 1000 + 1) {
            for (record in rides) costs += TripCost(record.key, (price * record.meters!! / (km * 1000)).roundToInt())
        }
        latest = base.copy(rate = rate, range = distance, delta = a.forecast?.let { km - it },
            distance = km, count = end - start + 1)
    }
    return latest.copy(trips = costs)
}
