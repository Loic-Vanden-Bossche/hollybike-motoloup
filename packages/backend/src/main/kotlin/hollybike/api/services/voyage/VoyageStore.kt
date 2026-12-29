package hollybike.api.services.voyage

import hollybike.api.services.group.GroupDenied
import hollybike.api.services.group.RideSession
import hollybike.api.services.group.rideSession
import hollybike.api.services.trip.*
import hollybike.api.services.workshop.StepRef
import hollybike.api.services.workshop.WorkshopRoom
import hollybike.api.services.workshop.WorkshopTrack
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.user.EUserStatus
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection

internal val serviceOrder = compareBy<Service> { it.start }.thenBy { it.id }

internal class VoyageAccess(
    val ride: RideSession, val club: Int, val activity: String, val members: Map<Int, String>,
    val days: List<TripDay>, val routes: List<StepRef>, val revision: Int, val version: Int,
    val plan: VoyagePlan, val to: Long,
) {
    val event = ride.event
    val self = ride.caller.id
    val manager = ride.caller.organizer
    val phase = ride.group.phase
    val from = ride.group.start
    val now = ride.group.now
    val services = plan.services.filter { s -> s.step == null || routes.any { it.step == s.step } }.sortedWith(serviceOrder)
    val attending = services.associate { service ->
        service.id to plan.seats[service.id].orEmpty().filter { it.state == "confirmed" }.map { it.member }
    }
    val stages = plan.stages.takeIf { data ->
        routes.any { it.step == data.firstOrNull()?.step && it.base == plan.source }
    }.orEmpty()

    fun day(id: Int?): TripDay = days.find { it.id == id } ?: throw TripConflict()
    fun service(id: Int?): Service = services.find { it.id == id } ?: throw TripConflict()
    fun route(step: Int?): StepRef = routes.find { it.step == step } ?: throw TripDenied()
    fun organizer() { if (!manager) throw TripDenied() }

    fun check(command: VoyageChange, readOnly: Boolean = false) {
        if (!readOnly && phase in setOf(EEventStatus.Cancelled, EEventStatus.Finished)) throw TripDenied()
        if (command.revision == revision) return
        // Concurrent requests from other riders can still queue for the last bed. A stale
        // program or an edit from another device of the same rider must be reviewed.
        val seen = command.revision
        if (command.action == "join" && seen in plan.programVersion..revision &&
            seen >= (plan.lastEdit[self] ?: 0)) return
        throw TripConflict()
    }

    private fun slot(s: Service): Slot {
        val places = plan.seats[s.id].orEmpty()
        val own = places.find { it.member == self }
        val list = if (manager) places.map {
            Attendee(it.member, members.getValue(it.member), it.state, it.expires)
        } else emptyList()
        return Slot(s.id, s.day, s.name, s.kind, s.start, s.end, s.offset, s.endOffset, s.activity, s.meters,
            s.destination, s.capacity, s.deadline, s.booking, s.step, s.pause,
            places.count { it.state == "confirmed" }, places.count { it.state == "waiting" },
            places.count { it.state == "offered" }, own?.state, own?.expires, list)
    }

    fun view(created: Int? = null): VoyageView {
        val byDay = services.groupBy { it.day }
        val dayViews = days.map { day ->
            val rows = byDay[day.id].orEmpty()
            val counted = rows.filter { it.kind in transport && (manager || self in attending.getValue(it.id)) }
            val totals = counted.groupingBy { it.kind }.fold(0) { total, s -> total + s.meters }
            val present = rows.flatMap { attending.getValue(it.id) }.distinct().size
            DaySummary(day.id, day.date, day.title, day.start, day.finish, day.offset, day.endOffset,
                day.bookings.map { BookingSummary(it.kind, it.name, it.at, it.confirmed) }, present, totals)
        }
        val equipment = plan.gear.filter { !it.personal || it.carrier == self }
            .map { it.copy(carrierName = members[it.carrier]) }
        return VoyageView(event, self, manager, revision, phase, from, to, activity, dayViews, services.map(::slot),
            plan.choices[self], equipment, plan.needs[self].orEmpty(), plan.supplies, gaps(), plan.lodgings,
            routes.map { Step(it.step, it.name, it.activity) }, stages, created)
    }
}

internal fun Connection.readPlan(event: Int) = prepareStatement("SELECT revision,plan FROM event_voyages WHERE event=?").use {
    it.setInt(1, event)
    it.executeQuery().use { r ->
        if (r.next()) r.getInt(1) to Json.decodeFromString<VoyagePlan>(r.getString(2)) else 0 to VoyagePlan()
    }
}

internal fun Connection.writeVoyage(event: Int, version: Int, plan: VoyagePlan, fromTemplate: Boolean = false) {
    val body = Json.encodeToString(plan)
    require(body.length <= 6_000_000)
    prepareStatement("""
        INSERT INTO event_voyages(event,revision,plan,from_template) VALUES(?,?,?,?)
        ON CONFLICT(event) DO UPDATE SET revision=excluded.revision, plan=excluded.plan
    """).use {
        it.setInt(1, event)
        it.setInt(2, version)
        it.setString(3, body)
        it.setBoolean(4, fromTemplate)
        it.executeUpdate()
    }
}

internal fun Connection.voyageAccess(event: Int, user: Int, lock: Boolean = false): VoyageAccess {
    val ride = try {
        rideSession(event, user, lock, includeClosed = true)
    } catch (_: GroupDenied) {
        throw TripDenied()
    }
    val workshop = WorkshopRoom(this, ride, lock)
    val routes = workshop.steps
    val (club, activity, to) = prepareStatement("""
        SELECT association,activity,end_date_time FROM events WHERE id_event=?
    """).use {
        it.setInt(1, event)
        it.executeQuery().use { r ->
            if (!r.next()) throw TripDenied()
            Triple(r.getInt(1), r.getString(2), r.getTimestamp(3)?.time ?: throw TripDenied())
        }
    }
    val joined = linkedMapOf<Int, String>()
    val members = linkedMapOf<Int, String>()
    prepareStatement("""
        SELECT p.id_participation,p.joined_date_time,u.id_user,u.username
        FROM event_participations p JOIN users u ON p."user"=u.id_user
        WHERE p.event=? AND p.is_joined AND u.association=? AND u.status=?
    """ + if (lock) " FOR SHARE OF p,u" else "").use {
        it.setInt(1, event)
        it.setInt(2, club)
        it.setInt(3, EUserStatus.Enabled.value)
        it.executeQuery().use { r ->
            while (r.next()) {
                joined[r.getInt(3)] = "${r.getInt(1)}-${r.getTimestamp(2).time}"
                members[r.getInt(3)] = r.getString(4)
            }
        }
    }
    if (user !in joined) throw TripDenied()
    val (dayVersion, days) = prepareStatement("SELECT revision,days FROM event_trips WHERE event=?").use {
        it.setInt(1, event)
        it.executeQuery().use { r ->
            if (r.next()) r.getInt(1) to Json.decodeFromString<List<TripDay>>(r.getString(2)).map { d -> d.identified() }
            else 0 to emptyList()
        }
    }
    val (version, stored) = readPlan(event)
    val plan = stored.active(joined, ride)
    return VoyageAccess(ride, club, activity, members, days, routes, dayVersion + version, version, plan, to)
}

internal class VoyageStore(private val db: Database) {
    private fun <T> enter(event: Int, user: Int, lock: Boolean, action: Connection.(VoyageAccess) -> T): T = transaction(db) {
        val sql = connection.connection as Connection
        if (!lock) sql.createStatement().use { it.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY") }
        sql.action(sql.voyageAccess(event, user, lock))
    }

    fun view(event: Int, user: Int) = enter(event, user, false) { it.view() }
    fun clock(event: Int, user: Int, c: VoyageChange) = enter(event, user, false) {
        it.check(c, readOnly = true)
        it.clock(c)
    }

    fun template(event: Int, user: Int, c: VoyageChange) = enter(event, user, false) {
        it.check(c, readOnly = true)
        it.template(checksFor(it))
    }

    suspend fun split(event: Int, user: Int, c: VoyageChange, load: suspend (String) -> ByteArray?): Pair<Proposal, String> {
        val (ref, context) = enter(event, user, false) {
            it.check(c, readOnly = true)
            it.route(c.step) to it
        }
        val bytes = ref.route.path?.let { load(it) } ?: throw TripConflict()
        val route = WorkshopTrack.read(bytes)
        require(route.lines.size == 1)
        val options = requireNotNull(c.split)
        require(options.points.isEmpty() && options.count == context.days.size)
        return options.copy(points = route.lines.single(), activity = ref.activity).distribute(context, ref.step) to ref.base
    }

    fun change(event: Int, user: Int, c: VoyageChange, proposal: Pair<Proposal, String>? = null): VoyageView =
        enter(event, user, true) { a ->
            if (c.action == "reuse") {
                a.check(c, readOnly = true)
                return@enter a.view(reuse(a, c))
            }
            a.check(c)
            val plan = when (c.action) {
                "service", "removeService", "offer", "accept", "decline", "join", "leave" -> a.reserve(c)
                "gear", "take", "release", "removeGear", "copyGear" -> a.equipment(c)
                "need", "supply", "removeSupply", "lodging", "removeLodging" -> a.resources(c)
                "applySplit" -> {
                    a.organizer()
                    if (proposal == null || a.route(c.step).base != proposal.second) throw TripConflict()
                    a.plan.copy(stages = proposal.first.stages, source = proposal.second)
                }
                else -> throw IllegalArgumentException()
            }
            writeVoyage(event, a.version + 1, plan.copy(lastEdit = plan.lastEdit + (user to (a.revision + 1))))
            voyageAccess(event, user).view()
        }
}
