package hollybike.api.services.voyage

import hollybike.api.services.trip.TripConflict
import hollybike.api.services.trip.TripDenied
import hollybike.api.types.event.activities

internal fun VoyageAccess.equipment(c: VoyageChange): VoyagePlan {
    var next = plan.next
    val items = plan.gear.toMutableList()
    when (c.action) {
        "gear" -> {
            val item = requireNotNull(c.gear)
            day(item.day)
            if (!item.personal) organizer()
            require(item.id == 0 && item.name.label() && (item.bag.isEmpty() || item.bag.label(60)))
            require(item.quantity in 1..100 && (item.grams == null || item.grams in 1..200000))
            items += item.copy(id = next++, carrier = if (item.personal) self else null, carrierName = null)
        }
        "copyGear" -> {
            val personal = requireNotNull(c.personal)
            if (!personal) organizer()
            val source = day(c.day)
            val target = day(c.target)
            require(source.id != target.id)
            val original = items.filter {
                it.day == source.id && it.personal == personal && (!personal || it.carrier == self)
            }
            require(original.isNotEmpty())
            original.forEach { items += it.copy(id = next++, day = target.id, carrier = if (personal) self else null) }
        }
        else -> {
            val i = items.indexOfFirst { it.id == c.id && (!it.personal || it.carrier == self) }
            if (i < 0) throw TripConflict()
            val item = items[i]
            when (c.action) {
                "removeGear" -> {
                    if (!item.personal) organizer()
                    items.removeAt(i)
                }
                "take" -> {
                    if (item.personal || item.carrier != null) throw TripConflict()
                    val present = services.any { it.day == item.day && self in attending.getValue(it.id) }
                    if (!present && (!manager || self in plan.choices)) throw TripDenied()
                    items[i] = item.copy(carrier = self)
                }
                "release" -> {
                    if (item.personal || item.carrier != self && !manager) throw TripDenied()
                    items[i] = item.copy(carrier = null)
                }
            }
        }
    }
    require(items.size <= 5000 && items.count { it.personal && it.carrier == self } <= 500)
    return plan.copy(next = next, gear = items)
}

private fun kinds(activity: String) = listOf("water", "food", if (activity == "moto") "fuel" else "power")

internal fun VoyageAccess.resources(c: VoyageChange): VoyagePlan {
    if (c.action == "need") {
        val n = requireNotNull(c.need)
        day(n.day)
        require(n.kind in kinds(n.activity) && n.activity in activities && n.meters in 0..5_000_000)
        val rows = plan.needs[self].orEmpty().filterNot {
            it.day == n.day && it.activity == n.activity && it.kind == n.kind
        }
        val choices = if (n.meters == 0) rows else rows + n
        return plan.copy(needs = plan.needs + (self to choices))
    }
    organizer()
    return when (c.action) {
        "supply" -> {
            val s = requireNotNull(c.supply)
            day(s.day)
            require(s.activity in activities && s.kind in kinds(s.activity) && s.name.label())
            require(s.meters in 0..5_000_000 && (s.checked == null || s.checked in 1..now))
            if (s.id == 0) {
                require(plan.supplies.size < 2000)
                plan.copy(supplies = plan.supplies + s.copy(id = plan.next), next = plan.next + 1)
            } else {
                if (plan.supplies.none { it.id == s.id && it.day == s.day }) throw TripConflict()
                plan.copy(supplies = plan.supplies.map { if (it.id == s.id) s else it })
            }
        }
        "removeSupply" -> {
            val existing = plan.supplies.find { it.id == c.id } ?: throw TripConflict()
            plan.copy(supplies = plan.supplies - existing)
        }
        "lodging" -> {
            val l = requireNotNull(c.lodging)
            day(l.day)
            require(l.name.label())
            if (l.id == 0) {
                require(plan.lodgings.size < 500)
                plan.copy(lodgings = plan.lodgings + l.copy(id = plan.next), next = plan.next + 1)
            } else {
                if (plan.lodgings.none { it.id == l.id && it.day == l.day }) throw TripConflict()
                plan.copy(lodgings = plan.lodgings.map { if (it.id == l.id) l else it })
            }
        }
        "removeLodging" -> {
            val existing = plan.lodgings.find { it.id == c.id } ?: throw TripConflict()
            plan.copy(lodgings = plan.lodgings - existing)
        }
        else -> throw IllegalArgumentException()
    }
}

private fun largestGap(total: Int, stops: List<Int>): Int =
    (listOf(0) + stops.sorted() + total).zipWithNext { a, b -> b - a }.max()

internal fun VoyageAccess.gaps(): List<Gap> = buildList {
    val legs = services.filter { it.kind == "ride" }.groupBy { it.day to it.activity }
    val stagesByKey = stages.associateBy { it.day to route(it.step).activity }
    for (key in legs.keys + stagesByKey.keys) {
        val (day, mode) = key
        val rows = legs[key].orEmpty()
        val total = rows.sumOf { it.meters }.takeIf { it > 0 } ?: stagesByKey[key]?.meters ?: 0
        val people = if (rows.isEmpty()) members.keys else rows.flatMap { attending.getValue(it.id) }.toSet()
        for (kind in kinds(mode)) {
            val values = people.mapNotNull { member ->
                plan.needs[member]?.find { it.day == day && it.activity == mode && it.kind == kind }?.meters
            }
            val stops = plan.supplies.filter {
                it.day == day && it.activity == mode && it.kind == kind && it.meters <= total
            }
            add(Gap(day, mode, kind, total, largestGap(total, stops.filterNot { it.backup }.map { it.meters }),
                largestGap(total, stops.map { it.meters }), values.minOrNull(), people.size - values.size))
        }
    }
}
