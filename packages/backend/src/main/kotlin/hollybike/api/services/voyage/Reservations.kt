package hollybike.api.services.voyage

import hollybike.api.services.group.RideSession
import hollybike.api.services.trip.TripConflict
import hollybike.api.services.trip.TripDay
import hollybike.api.types.event.activities
import java.sql.Connection

internal val transport = setOf("ride", "train", "ferry", "walk", "luggage")
private val serviceKinds = transport + setOf("meal", "stay", "activity")
internal fun String.label(length: Int = 100) = isNotBlank() && this.length <= length && none(Char::isISOControl)

private class Timeline(private val rows: List<Service>) {
    private val positions = rows.withIndex().associate { it.value.id to it.index }

    // Ordering alone is insufficient if an overnight stay ends after the rider's last leg.
    fun covers(choice: Choice): Boolean {
        val start = positions[choice.from] ?: return false
        val finish = positions[choice.to] ?: return false
        return finish >= start && choice.services.all { id ->
            val i = positions[id] ?: return@all false
            i in start..finish && rows[i].end <= rows[finish].end
        }
    }
}

// Recompute the personal timeline from surviving requests. Never restore a bed or an
// assignment from an earlier registration, even when the participation row was reused.
private fun VoyagePlan.reconcile(): VoyagePlan {
    val rows = services.sortedWith(serviceOrder)
    val ids = rows.mapTo(mutableSetOf()) { it.id }
    val valid = seats.filterKeys { it in ids }
    val byMember = mutableMapOf<Int, MutableList<Int>>()
    val present = mutableSetOf<Pair<Int, Int>>()
    for (s in rows) {
        for (seat in valid[s.id].orEmpty()) {
            byMember.getOrPut(seat.member) { mutableListOf() }.add(s.id)
            if (seat.state == "confirmed") present.add(seat.member to s.day)
        }
    }
    val timeline = Timeline(rows)
    val retained = choices.mapNotNull { (member, choice) ->
        val requested = byMember[member] ?: return@mapNotNull null
        val current = choice.copy(services = requested)
        member to if (timeline.covers(current)) current else Choice(requested.first(), requested.last(), requested)
    }.toMap()
    return copy(services = rows, seats = valid, choices = retained, gear = gear.map { item ->
        val member = item.carrier
        if (!item.personal && member != null && member in choices && (member to item.day) !in present)
            item.copy(carrier = null) else item
    })
}

internal fun VoyagePlan.active(membership: Map<Int, String>, ride: RideSession): VoyagePlan {
    val current = membership.filter { (user, stamp) -> joined[user] == stamp }.keys
    val byUser = ride.group.members.associateBy { it.id }
    val byId = services.associateBy { it.id }
    val now = ride.group.now
    return copy(
        joined = membership,
        lastEdit = lastEdit.filterKeys { it in current },
        choices = choices.filterKeys { it in current },
        needs = needs.filterKeys { it in current },
        gear = gear.mapNotNull { item ->
            if (item.carrier == null || item.carrier in current) item
            else if (item.personal) null else item.copy(carrier = null)
        },
        seats = seats.mapValues { (id, places) ->
            val s = byId.getValue(id)
            places.filter { place ->
                val m = byUser[place.member] ?: return@filter false
                place.member in current && (s.step == null || ride.allowedStep(m, s.step, s.activity)) &&
                    (place.state == "confirmed" || (place.expires ?: Long.MAX_VALUE) > now && (s.deadline ?: s.start) > now)
            }
        },
    ).reconcile()
}

private fun Service.validate(a: VoyageAccess) {
    val date = a.day(day)
    require(name.label() && kind in serviceKinds && activity in activities)
    require(start in date.start..date.finish && end in start..a.to)
    require(offset in -720..840 && endOffset in -720..840 && pause in 0..1440)
    require(meters in 0..5_000_000 && (kind in transport || meters == 0))
    require(destination.isEmpty() || destination.label(160))
    require(booking.isNullOrEmpty() || booking.label(160))
    require(capacity == null || capacity in 1..100000)
    require(deadline == null || deadline in 1..start)
    if (step != null) require(kind == "ride" && a.route(step).activity == activity)
}

private fun VoyageAccess.serviceChange(c: VoyageChange): VoyagePlan {
    organizer()
    val changed = if (c.action == "removeService") {
        val old = service(c.id)
        if (!plan.seats[old.id].isNullOrEmpty()) throw TripConflict()
        plan.copy(services = plan.services - old)
    } else {
        val raw = requireNotNull(c.service)
        val s = raw.copy(activity = raw.activity.ifEmpty { activity })
        s.validate(this)
        if (s.id == 0) {
            require(plan.services.size < 400)
            plan.copy(next = plan.next + 1, services = plan.services + s.copy(id = plan.next))
        } else {
            val old = service(s.id)
            val booked = plan.seats[s.id].orEmpty()
            if (booked.isNotEmpty() && (old.kind != s.kind || old.day != s.day ||
                        old.activity != s.activity || old.step != s.step)) throw TripConflict()
            if (booked.count { it.state != "waiting" } > (s.capacity ?: Int.MAX_VALUE)) throw TripConflict()
            if (booked.any { (it.expires ?: 0) > (s.deadline ?: s.start) }) throw TripConflict()
            plan.copy(services = plan.services.map { if (it.id == s.id) s else it })
        }
    }
    val timeline = Timeline(changed.services.sortedWith(serviceOrder))
    if (changed.choices.values.any { !timeline.covers(it) }) throw TripConflict()
    return changed.copy(programVersion = revision + 1).reconcile()
}

private fun VoyageAccess.request(choice: Choice?): VoyagePlan {
    val wanted = choice?.services.orEmpty().toSet()
    if (choice != null) {
        require(wanted.isNotEmpty() && wanted.size == choice.services.size && Timeline(services).covers(choice))
    }
    val positions = plan.seats.toMutableMap()
    for (s in plan.services) {
        val old = positions[s.id].orEmpty()
        if (s.id !in wanted) {
            positions[s.id] = old.filter { it.member != self }
        } else if (old.none { it.member == self }) {
            if ((s.deadline ?: s.start) <= now) throw TripConflict()
            val full = old.size >= (s.capacity ?: Int.MAX_VALUE) || old.any { it.state == "waiting" }
            positions[s.id] = old + Place(self, if (full) "waiting" else "confirmed")
        }
    }
    // Keep the previous bounds through reconciliation to release equipment for days left.
    val choices = if (choice == null) plan.choices else plan.choices + (self to choice)
    val equipment = if (choice != null) plan.gear else plan.gear.map {
        if (!it.personal && it.carrier == self) it.copy(carrier = null) else it
    }
    return plan.copy(choices = choices, seats = positions, gear = equipment).reconcile()
}

internal fun VoyageAccess.reserve(c: VoyageChange): VoyagePlan {
    when (c.action) {
        "service", "removeService" -> return serviceChange(c)
        "join" -> return request(requireNotNull(c.participation))
        "leave" -> return request(null)
    }
    val s = service(c.id)
    val seats = plan.seats[s.id].orEmpty()
    val places = if (c.action == "offer") {
        organizer()
        val end = requireNotNull(c.expires)
        require(end in (now + 1)..(s.deadline ?: s.start))
        if (seats.count { it.state != "waiting" } >= (s.capacity ?: Int.MAX_VALUE)) throw TripConflict()
        val first = seats.find { it.state == "waiting" } ?: throw TripConflict()
        seats.map { if (it == first) it.copy(state = "offered", expires = end) else it }
    } else {
        val option = seats.find { it.member == self && it.state == "offered" } ?: throw TripConflict()
        if (c.action == "accept") seats.map {
            if (it == option) it.copy(state = "confirmed", expires = null) else it
        } else seats - option
    }
    return plan.copy(seats = plan.seats + (s.id to places)).reconcile()
}

// The v1 editor and the detailed voyage use the same event lock and transaction.
// Changes to relative times move bookings and deadlines, never recorded expense shares.
internal fun Connection.updateVoyageDay(
    event: Int, previous: TripDay, day: TripDay?, finish: Long, confirmRemoval: Boolean,
) {
    val (version, plan) = readPlan(event)
    val target = previous.id
    val hasStage = plan.stages.any { it.day == target }
    if (day == null) {
        // Older clients know only event_trips. A conflict asks them to refresh without
        // disclosing whether a member has a private ticket or a family link.
        if (!confirmRemoval) {
            val assigned = hasStage || plan.services.any { it.day == target } || plan.gear.any { it.day == target } ||
                plan.lodgings.any { it.day == target } || plan.supplies.any { it.day == target } ||
                plan.needs.values.any { list -> list.any { it.day == target } }
            if (assigned) throw TripConflict()
            val files = prepareStatement("""
                SELECT EXISTS(SELECT 1 FROM voyage_documents WHERE event=? AND day=?)
                    OR EXISTS(SELECT 1 FROM voyage_links WHERE event=? AND day=?)
            """).use {
                it.setInt(1, event)
                it.setInt(2, target)
                it.setInt(3, event)
                it.setInt(4, target)
                it.executeQuery().use { r -> r.next(); r.getBoolean(1) }
            }
            if (files) throw TripConflict()
        }
        for (table in listOf("voyage_documents", "voyage_links")) {
            prepareStatement("DELETE FROM $table WHERE event=? AND day=?").use {
                it.setInt(1, event)
                it.setInt(2, previous.id)
                it.executeUpdate()
            }
        }
    }
    if (version == 0) return
    val shifted = if (day == null) {
        plan.copy(services = plan.services.filterNot { it.day == target }, gear = plan.gear.filterNot { it.day == target },
            needs = plan.needs.mapValues { (_, rows) -> rows.filterNot { it.day == target } },
            supplies = plan.supplies.filterNot { it.day == target }, lodgings = plan.lodgings.filterNot { it.day == target },
            stages = if (hasStage) emptyList() else plan.stages, source = if (hasStage) null else plan.source)
    } else {
        val shift = day.start - previous.start
        plan.copy(services = plan.services.map { s ->
            if (s.day != day.id) s else {
                if (s.start + shift > day.finish || s.end + shift > finish) throw TripConflict()
                s.copy(start = s.start + shift, end = s.end + shift, deadline = s.deadline?.plus(shift),
                    offset = if (s.offset == previous.offset) day.offset else s.offset,
                    endOffset = if (s.endOffset == previous.endOffset) day.endOffset else s.endOffset)
            }
        })
    }
    if (day != null) {
        val timeline = Timeline(shifted.services.sortedWith(serviceOrder))
        if (shifted.choices.values.any { !timeline.covers(it) }) throw TripConflict()
    }
    val dayRevision = prepareStatement("SELECT revision FROM event_trips WHERE event=?").use {
        it.setInt(1, event)
        it.executeQuery().use { r -> r.next(); r.getInt(1) + 1 }
    }
    writeVoyage(event, version + 1, shifted.copy(programVersion = version + 1 + dayRevision).reconcile())
}
