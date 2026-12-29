package hollybike.api.services.waitlist

import hollybike.api.types.event.EEventStatus
import hollybike.api.services.club.write
import hollybike.api.services.club.rows
import hollybike.api.types.event.participation.EEventRole
import hollybike.api.types.user.EUserStatus
import kotlinx.serialization.Serializable
import java.sql.Connection
import kotlin.time.Clock
import kotlin.time.Instant

@Serializable
internal data class WaitChange(
    val action: String, val people: Int? = null, val bikes: Int? = null, val minutes: Int? = null,
    val version: Int? = null, val request: Int? = null, val pilot: Int? = null, val open: Boolean? = null,
)

@Serializable
internal data class PlaceRequest(
    val id: Int, val name: String, val position: Int, val pilot: String?, val deadline: Long?, val priority: Boolean,
)

@Serializable
internal data class WaitStatus(
    val people: Int?, val bikes: Int?, val minutes: Int, val version: Int, val now: Long, val start: Long,
    val registered: Int, val motorcycles: Int, val held: Int, val heldBikes: Int, val waiting: Int,
    val manager: Boolean, val joined: Boolean, val canOfferSeat: Boolean, val seatOpen: Boolean,
    val pilots: Map<String, String>, val mine: PlaceRequest?, val queue: List<PlaceRequest>,
)

internal class WaitDenied : RuntimeException()
internal class WaitConflict(message: String) : RuntimeException(message)

internal data class Rider(
    val id: Int, val participation: Int, val name: String, val organizer: Boolean,
    val pilot: Int?, val seat: Boolean, val pace: String,
)

internal data class Request(
    val id: Int, val member: Int, val name: String, val pilot: Int?, val priority: Boolean,
    val deadline: Long?, val remindAt: Long?, val announced: Boolean, val eligible: Boolean,
)

// The event row is the common lock for registration, group edits, withdrawals and the timer.
// The clock is sampled after the lock so a blocked confirmation cannot outlive its offer.
internal class Registration private constructor(
    private val sql: Connection, val event: Int, val name: String, val start: Long, val phase: EEventStatus,
    private val moto: Boolean,
    val now: Long, private var people: Int?, private var bikes: Int?, private var minutes: Int, private var version: Int,
) {
    companion object {
        // A subsequent republication must never restore old invitations or seat consent.
        fun close(sql: Connection, event: Int) {
            hollybike.api.services.access.withdrawPublication(sql, event)
            sql.write("DELETE FROM club_listings WHERE event=?", event)
            sql.prepareStatement("DELETE FROM event_waitlist WHERE event=?").use {
                it.setInt(1, event)
                it.executeUpdate()
            }
            sql.prepareStatement("""
                UPDATE event_ride_members m SET seat_open=false FROM event_participations p
                WHERE p.event=? AND m.participation=p.id_participation AND m.seat_open
            """).use {
                it.setInt(1, event)
                it.executeUpdate()
            }
        }

        fun lock(sql: Connection, event: Int): Registration? = sql.prepareStatement("""
            SELECT name, start_date_time, end_date_time, status, people_limit, bike_limit, offer_minutes, capacity_version, activity
              FROM events WHERE id_event=? FOR UPDATE
        """).use {
            it.setInt(1, event)
            it.executeQuery().use { r ->
                if (!r.next()) return null
                val at = Clock.System.now()
                val start = r.getTimestamp(2).time
                val end = r.getTimestamp(3)?.let { t -> Instant.fromEpochMilliseconds(t.time) }
                val phase = EEventStatus.at(EEventStatus[r.getInt(4)], Instant.fromEpochMilliseconds(start), end, at)
                Registration(sql, event, r.getString(1), start, phase, r.getString(9) == "moto", at.toEpochMilliseconds(),
                    r.getObject(5) as Int?, r.getObject(6) as Int?, r.getInt(7), r.getInt(8))
            }
        }
    }

    // Read after obtaining the event lock, in a new statement. A concurrent
    // approval may have committed while SELECT FOR UPDATE was waiting.
    private val outside by lazy {
        sql.prepareStatement("SELECT registered,reserved FROM event_external_places WHERE event=?").use {
            it.setInt(1, event)
            it.executeQuery().use { rows ->
                if (rows.next()) rows.getInt(1) to rows.getInt(2) else 0 to 0
            }
        }
    }
    private val external get() = outside.first + outside.second

    private val limited get() = people != null || bikes != null
    private val scheduled get() = phase == EEventStatus.Scheduled && start > now
    private val riders by lazy {
        sql.prepareStatement("""
            SELECT p."user", p.id_participation, u.username, p.role, m.pilot, m.seat_open, m.pace,
                   u.status=? AND u.association=e.association
            FROM event_participations p JOIN users u ON u.id_user=p."user"
            JOIN events e ON e.id_event=p.event
            LEFT JOIN event_ride_members m ON m.participation=p.id_participation
            WHERE p.event=? AND p.is_joined
        """).use {
            it.setInt(1, EUserStatus.Enabled.value)
            it.setInt(2, event)
            it.executeQuery().use { r ->
                buildList {
                    while (r.next()) add(Rider(r.getInt(1), r.getInt(2), r.getString(3),
                        r.getInt(4) == EEventRole.Organizer.value, r.getObject(5) as Int?,
                        r.getBoolean(6) && r.getBoolean(8), r.getString(7) ?: "main"))
                }
            }
        }
    }
    private val bySeat by lazy { riders.associateBy { it.participation } }
    private val occupied by lazy { riders.mapNotNull { it.pilot }.toSet() }
    private val motorcycles get() = riders.count { it.pilot == null }
    private val volunteers get() = if (!moto) emptyList() else riders.filter { it.seat && it.pilot == null && it.participation !in occupied }

    private fun requests(): List<Request> = sql.prepareStatement("""
        SELECT w.id, w.member, u.username, w.pilot, w.priority, w.deadline, w.remind_at, w.announced,
            u.status=? AND u.association=e.association
        FROM event_waitlist w JOIN users u ON u.id_user=w.member JOIN events e ON w.event=e.id_event
        WHERE w.event=? ORDER BY w.priority DESC, w.id
    """).use {
        it.setInt(1, EUserStatus.Enabled.value)
        it.setInt(2, event)
        it.executeQuery().use { r ->
            buildList {
                while (r.next()) add(Request(r.getInt(1), r.getInt(2), r.getString(3), r.getObject(4) as Int?,
                    r.getBoolean(5), r.getObject(6) as Long?, r.getObject(7) as Long?, r.getBoolean(8), r.getBoolean(9)))
            }
        }
    }

    private fun remove(id: Int) {
        sql.prepareStatement("DELETE FROM event_waitlist WHERE event=? AND id=?").use {
            it.setInt(1, event)
            it.setInt(2, id)
            it.executeUpdate()
        }
    }

    private fun offer(row: Request, until: Long = minOf(start, now + minutes * 60000L)): Request {
        val reminder = until - minOf(1800000L, (until - now) / 4)
        sql.prepareStatement("UPDATE event_waitlist SET deadline=?, remind_at=?, announced=false WHERE id=?").use {
            it.setLong(1, until)
            it.setLong(2, reminder)
            it.setInt(3, row.id)
            it.executeUpdate()
        }
        return row.copy(deadline = until, remindAt = reminder, announced = false)
    }

    // Recompute from durable rows. A rider waiting for a motorcycle slot cannot block a passenger.
    fun reconcile(): List<Request> {
        val rows = requests()
        if (rows.isEmpty()) return rows
        val seats = volunteers.map { it.participation }.toSet()
        val users = riders.map { it.id }.toSet()
        val valid = rows.mapNotNull { row ->
            when {
                !scheduled || !row.eligible || row.member in users || (row.pilot != null && row.pilot !in seats) ||
                    (row.deadline != null && row.deadline <= now) -> { remove(row.id); null }
                row.deadline != null && row.deadline > start -> offer(row, start)
                else -> row
            }
        }
        var persons = riders.size + external + valid.count { it.deadline != null }
        var vehicles = motorcycles + external + valid.count { it.deadline != null && it.pilot == null }
        return valid.map { row ->
            if (row.deadline != null || !fits(persons + 1, vehicles + if (row.pilot == null) 1 else 0)) row
            else {
                persons++
                if (row.pilot == null) vehicles++
                offer(row)
            }
        }
    }

    private fun fits(persons: Int, vehicles: Int) =
        persons <= (people ?: Int.MAX_VALUE) && vehicles <= (bikes ?: Int.MAX_VALUE)

    private fun available(rows: List<Request>, persons: Int, vehicles: Int) =
        fits(riders.size + external + persons + rows.count { it.deadline != null },
            motorcycles + external + vehicles + rows.count { it.deadline != null && it.pilot == null })

    fun remaining(): Int? {
        val held = reconcile().filter { it.deadline != null }
        return listOfNotNull(
            people?.minus(riders.size + external + held.size),
            bikes?.minus(motorcycles + external + held.count { it.pilot == null }),
        ).minOrNull()?.coerceAtLeast(0)
    }

    fun checkGroup(): Boolean {
        val rows = requests()
        if (!limited && rows.isEmpty()) return true
        val seats = volunteers.map { it.participation }.toSet()
        if (rows.any { it.pilot != null && it.pilot !in seats && (it.deadline ?: Long.MAX_VALUE) > now }) return false
        if (!available(reconcile(), 0, 0)) return false
        // Pairings made in the group editor also consume a volunteered seat.
        riders.filter { it.seat && (it.pilot != null || it.participation in occupied) }.forEach {
            setSeat(it.participation, false)
        }
        return true
    }

    private fun hasPass(ids: List<Int>): Boolean {
        if (outside.first == 0 || ids.isEmpty()) return false
        return sql.rows("""
            SELECT u.id_user FROM discovery_passes p JOIN users u ON lower(u.email)=p.email
            WHERE p.event=? AND p.state='accepted'
        """, event) { getInt(1) }.any { it in ids }
    }

    fun mayAdd(ids: List<Int>): Boolean {
        if (hasPass(ids)) return false
        val rows = reconcile()
        return rows.none { it.member in ids } && (!limited || phase != EEventStatus.Now) &&
            available(rows, ids.size, ids.size)
    }

    // Confirm only a specific live offer. Direct/legacy clients cannot consume another member's reservation.
    fun admit(user: Int, pilot: Int?, ticket: Int?): Rider? {
        if (hasPass(listOf(user))) throw WaitConflict("Vous avez déjà un pass pour cette sortie.")
        val rows = reconcile()
        val mine = rows.find { it.member == user }
        if (ticket != null) {
            if (mine == null || mine.id != ticket || mine.deadline == null || pilot != null)
                throw WaitConflict("Cette proposition n’est plus disponible.")
            remove(mine.id)
            return mine.pilot?.let { bySeat.getValue(it) }
        }
        if (mine != null) throw WaitConflict("Consultez votre demande dans la liste d’attente.")
        if (limited && !scheduled) throw WaitConflict("Les inscriptions sont closes.")
        val driver = pilot?.let { availablePilot(it, rows) }
        if (!available(rows, 1, if (driver == null) 1 else 0)) throw WaitConflict("Complet. Rejoignez la liste d’attente.")
        return driver
    }

    private fun availablePilot(user: Int, rows: List<Request>): Rider {
        if (!limited || !scheduled) throw WaitConflict("La selle n’est plus proposée.")
        return volunteers.find { it.id == user && rows.none { row -> row.pilot == it.participation } }
            ?: throw WaitConflict("Cette selle est déjà prise.")
    }

    fun privateDrivers(): List<Rider> = riders.filter {
        moto && scheduled && !it.seat && it.pilot == null && it.participation !in occupied
    }

    fun confirmPassenger(member: Int, driver: Rider) {
        val waiting = reconcile()
        if (hasPass(listOf(member)) || driver !in privateDrivers() || waiting.any { it.member == member || it.pilot == driver.participation } ||
            riders.any { it.id == member } || !available(waiting, 1, 0)) {
            throw WaitConflict("La place n’est plus disponible. Consultez les inscriptions.")
        }
        val passenger = sql.rows("""
            INSERT INTO event_participations("user",event,role,is_joined,joined_date_time)
            VALUES(?,?,1,true,NOW() AT TIME ZONE 'UTC') ON CONFLICT ("user",event)
            DO UPDATE SET is_joined=true,left_date_time=NULL,joined_date_time=excluded.joined_date_time
            RETURNING id_participation
        """, member, event) { getInt(1) }.single()
        pair(passenger, driver)
    }

    fun pair(passenger: Int, driver: Rider) {
        sql.prepareStatement("""
            INSERT INTO event_ride_members(participation, pace, pilot) VALUES (?,?,?)
            ON CONFLICT (participation) DO UPDATE SET pilot=excluded.pilot, pace=excluded.pace, duty='rider', seat_open=false
        """).use {
            it.setInt(1, passenger)
            it.setString(2, driver.pace)
            it.setInt(3, driver.participation)
            it.executeUpdate()
        }
        setSeat(driver.participation, false)
    }

    private fun setSeat(participation: Int, open: Boolean) {
        sql.prepareStatement("""
            INSERT INTO event_ride_members(participation, seat_open) VALUES (?,?)
            ON CONFLICT (participation) DO UPDATE SET seat_open=excluded.seat_open
        """).use {
            it.setInt(1, participation)
            it.setBoolean(2, open)
            it.executeUpdate()
        }
    }

    fun manage(user: Int, change: WaitChange?): WaitStatus {
        val self = riders.find { it.id == user }
        val manager = self?.organizer == true
        val allowed = sql.prepareStatement("""
            SELECT 1 FROM users u JOIN events e ON u.association=e.association
            WHERE u.id_user=? AND u.status=? AND e.id_event=?
        """).use {
            it.setInt(1, user)
            it.setInt(2, EUserStatus.Enabled.value)
            it.setInt(3, event)
            it.executeQuery().use { r -> r.next() }
        }
        if (!allowed || (phase == EEventStatus.Pending && !manager)) throw WaitDenied()
        if (change == null) return status(user, self, reconcile())
        if (!scheduled && phase != EEventStatus.Pending) throw WaitConflict("Les inscriptions sont closes.")
        val rows = reconcile()
        when (change.action) {
            "limits" -> {
                if (!manager) throw WaitDenied()
                if (change.version != version) throw WaitConflict("Les limites ont changé. Actualisez la liste.")
                require(change.people == null || change.people in 1..10000)
                require(change.bikes == null || change.bikes in 1..10000)
                minutes = requireNotNull(change.minutes).also { require(it in 5..1440) }
                people = change.people
                bikes = change.bikes
                if (!available(rows, 0, 0)) throw WaitConflict("Limite inférieure aux inscriptions et propositions en cours.")
                sql.prepareStatement("""
                    UPDATE events SET people_limit=?, bike_limit=?, offer_minutes=?, capacity_version=capacity_version+1
                    WHERE id_event=?
                """).use {
                    it.setObject(1, people)
                    it.setObject(2, bikes)
                    it.setInt(3, minutes)
                    it.setInt(4, event)
                    it.executeUpdate()
                }
                version++
            }
            "seat" -> {
                if (!moto || !limited || !scheduled || self == null || self.pilot != null || self.participation in occupied) throw WaitDenied()
                if (rows.any { it.pilot == self.participation }) throw WaitConflict("Une demande est déjà liée à votre selle.")
                setSeat(self.participation, requireNotNull(change.open))
                return requireNotNull(lock(sql,event)).manage(user, null)
            }
            "queue" -> {
                if (hasPass(listOf(user))) throw WaitConflict("Vous avez déjà un pass pour cette sortie.")
                if (!limited || !scheduled || self != null) throw WaitDenied()
                if (rows.any { it.member == user }) throw WaitConflict("Vous êtes déjà sur la liste.")
                val driver = change.pilot?.let { availablePilot(it, rows) }
                sql.prepareStatement("INSERT INTO event_waitlist(event,member,pilot) VALUES (?,?,?)").use {
                    it.setInt(1, event)
                    it.setInt(2, user)
                    it.setObject(3, driver?.participation)
                    it.executeUpdate()
                }
            }
            "withdraw", "remove", "extend", "first" -> {
                val row = rows.find { it.id == change.request } ?: throw WaitConflict("Cette demande a expiré.")
                val permitted = if (change.action == "withdraw") row.member == user else manager
                if (!permitted) throw WaitDenied()
                when (change.action) {
                    "extend" -> {
                        val deadline = row.deadline ?: throw WaitConflict("Aucune proposition à prolonger.")
                        if (deadline >= start) throw WaitConflict("Le délai atteint déjà le départ.")
                        offer(row, minOf(start, deadline + minutes * 60000L))
                    }
                    "first" -> {
                        if (row.deadline != null) throw WaitConflict("Une place est déjà réservée.")
                        sql.prepareStatement("UPDATE event_waitlist SET priority=(id=?) WHERE event=?").use {
                            it.setInt(1, row.id)
                            it.setInt(2, event)
                            it.executeUpdate()
                        }
                    }
                    else -> remove(row.id)
                }
            }
            else -> throw IllegalArgumentException()
        }
        return status(user, self, reconcile())
    }

    private fun status(user: Int, self: Rider?, rows: List<Request>): WaitStatus {
        var position = 0
        val queue = rows.map {
            PlaceRequest(it.id, it.name, if (it.deadline == null) ++position else 0,
                it.pilot?.let { p -> bySeat[p]?.name }, it.deadline, it.priority)
        }
        val manager = self?.organizer == true
        return WaitStatus(people, bikes, minutes, version, now, start,
            riders.size + outside.first, motorcycles + outside.first,
            outside.second + rows.count { it.deadline != null },
            outside.second + rows.count { it.deadline != null && it.pilot == null }, position,
            manager, self != null, moto && scheduled && limited && self != null && self.pilot == null &&
                self.participation !in occupied && rows.none { it.pilot == self.participation },
            moto && self?.seat == true && scheduled && limited,
            if (self == null && limited && scheduled) volunteers.filter { r -> rows.none { it.pilot == r.participation } }
                .associate { it.id.toString() to it.name } else emptyMap(),
            queue.getOrNull(rows.indexOfFirst { it.member == user }),
            if (manager) queue else emptyList())
    }
}
