package hollybike.api.services.group

import hollybike.api.types.event.EEventStatus
import kotlinx.serialization.Serializable
import java.sql.Connection

@Serializable
internal data class RideIncident(
    val id: Int, val member: Int, val kind: String, val text: String, val pace: String, val at: Long,
    val version: Int, val helper: Int?, val state: String, val lat: Double?, val lon: Double?, val expires: Long?,
    @kotlinx.serialization.Transient val audience: Set<Int>? = null,
) {
    fun visibleTo(actor: RideMember) =
        actor.organizer || actor.id == member || actor.id == helper || (audience?.contains(actor.id) ?: (actor.pace == pace))

    fun change(actor: RideMember, command: BoardChange): RideIncident {
        if (!visibleTo(actor)) throw GroupDenied()
        if (state == "closed" || version != requireNotNull(command.version)) throw GroupConflict()
        val next = when (command.action) {
            "take" -> {
                if (actor.id == member) throw GroupDenied()
                if (state != "open") throw GroupConflict()
                copy(helper = actor.id, state = "taken")
            }
            "release", "fixed" -> {
                if (actor.id != helper) throw GroupDenied()
                if (command.action == "release") copy(helper = null, state = "open")
                else {
                    if (state != "taken") throw GroupConflict()
                    copy(state = "fixed")
                }
            }
            "closeIncident" -> {
                if (actor.id != member && !actor.organizer) throw GroupDenied()
                copy(state = "closed", lat = null, lon = null, expires = null)
            }
            else -> throw IllegalArgumentException()
        }
        return next.copy(version = version + 1)
    }
}

internal fun BoardChange.incidentDetails(): String {
    require(kind in setOf("mechanical", "flat", "accident", "stuck", "fuel", "other"))
    require((lat == null && lon == null) ||
        (lat != null && lat in -90.0..90.0 && lon != null && lon in -180.0..180.0))
    return text.orEmpty().trim().also {
        require(it.length <= 300 && it.none { c -> c.isISOControl() && c !in "\r\n\t" })
    }
}

// Expiry is frozen when the rider shares a single point. Extending an outing
// cannot renew it. Reads enforce the same limit between cleanup runs.
internal fun Connection.clearExpiredIncidents() {
    createStatement().use {
        it.executeUpdate("""
            UPDATE ride_incidents i SET lat=NULL, lon=NULL, expires_at=NULL FROM events e
            WHERE i.event=e.id_event AND i.expires_at IS NOT NULL AND (
                i.expires_at <= extract(epoch from now()) * 1000 OR e.status NOT IN (2,5)
                OR coalesce(e.end_date_time, e.start_date_time + interval '4 hours') <= now() AT TIME ZONE 'UTC'
            )
        """)
    }
}

internal class RideIncidents(private val sql: Connection, private val session: RideSession) {
    private val group = session.group
    private val caller = session.caller

    fun list(): List<RideIncident> {
        if (group.phase != EEventStatus.Now) return emptyList()
        val users = session.participants.entries.associate { it.value to it.key }
        return sql.prepareStatement("""
            SELECT id, participation, kind, details, pace, reported_at, version, helper, state, lat, lon, expires_at
                , ARRAY(SELECT r.participation FROM ride_incident_recipients r WHERE r.incident=i.id)
            FROM ride_incidents i WHERE event=? ORDER BY id DESC
        """).use {
            it.setInt(1, session.event)
            it.executeQuery().use { rows -> buildList {
                while (rows.next()) {
                    val member = users[rows.getInt(2)] ?: continue
                    val helper = users[rows.getInt(8)]
                    val state = rows.getString(9)
                    val expires = rows.getLong(12).takeIf { it > group.now }
                    val incident = RideIncident(
                        rows.getInt(1), member, rows.getString(3), rows.getString(4), rows.getString(5),
                        rows.getLong(6), rows.getInt(7), helper,
                        if (helper == null && state != "closed") "open" else state,
                        expires?.let { rows.getDouble(10) }, expires?.let { rows.getDouble(11) }, expires,
                        (rows.getArray(13).array as Array<*>).mapNotNull { users[it as Int] }.toSet(),
                    )
                    if (incident.visibleTo(caller)) add(incident)
                }
            } }
        }
    }

    private fun report(command: BoardChange) {
        val text = command.incidentDetails()
        val originalSignal = when (command.kind) {
            "mechanical", "flat" -> "mechanical"
            "fuel" -> "fuel"
            else -> null
        }
        sql.ensureRideMember(session.participation)
        val incident = sql.prepareStatement("""
            INSERT INTO ride_incidents(event, participation, kind, details, pace, reported_at, signal_at, lat, lon, expires_at)
            VALUES (?,?,?,?,?,?,?,?,?,?) ON CONFLICT DO NOTHING RETURNING id
        """).use {
            it.setInt(1, session.event)
            it.setInt(2, session.participation)
            it.setString(3, command.kind)
            it.setString(4, text)
            it.setString(5, caller.pace)
            it.setLong(6, group.now)
            it.setObject(7, caller.reported.takeIf { caller.signal == originalSignal })
            it.setObject(8, command.lat)
            it.setObject(9, command.lon)
            it.setObject(10, if (command.lat == null) null else minOf(group.now + 7_200_000L, session.end))
            it.executeQuery().use { rows -> if (!rows.next()) throw GroupConflict() else rows.getInt(1) }
        }
        val departure = session.branch(caller.id)
        val audience = group.members.filter {
            it.organizer || (if (departure != null) it.id in departure.members
                else it.pace == caller.pace && session.branch(it.id) == null && it.id != session.coordination.volunteer)
        }.map { it.id }.toSet()
        sql.prepareStatement("INSERT INTO ride_incident_recipients(incident, participation) VALUES (?,?)").use {
            for (id in audience) {
                it.setInt(1, incident)
                it.setInt(2, session.participants.getValue(id))
                it.addBatch()
            }
            it.executeBatch()
        }
        notifyBoard(sql, session.event, session.recipients { it.id in audience }, "incident")
    }

    fun applyChange(command: BoardChange): RideGroup {
        if (group.phase != EEventStatus.Now) throw GroupDenied()
        if (command.action == "incident") {
            report(command)
            return group
        }
        val id = requireNotNull(command.id)
        val incident = list().find { it.id == id } ?: throw GroupConflict()
        val next = incident.change(caller, command)
        val closing = next.state == "closed"
        val helper = next.helper?.let { session.participants.getValue(it) }
        if (helper != null) sql.ensureRideMember(helper)
        val purge = if (closing) ", lat=NULL, lon=NULL, expires_at=NULL" else ""
        sql.prepareStatement("UPDATE ride_incidents SET version=?, state=?, helper=?$purge WHERE id=? AND version=?").use {
            it.setInt(1, next.version)
            it.setString(2, next.state)
            it.setObject(3, helper)
            it.setInt(4, id)
            it.setInt(5, incident.version)
            if (it.executeUpdate() == 0) throw GroupConflict()
        }
        val affected = session.recipients {
            it.id == next.member || it.id == incident.helper || (next.state == "open" && incident.visibleTo(it))
        }
        notifyBoard(sql, session.event, affected, "assistance")
        if (!closing) return group
        // Do not publish a targeted incident as a group-wide signal. Only clear
        // the original quick signal if the rider has not changed it since.
        val cleared = sql.prepareStatement("""
            UPDATE event_ride_members m SET signal=NULL, reported=NULL FROM ride_incidents i
            WHERE i.id=? AND m.participation=i.participation AND m.reported=i.signal_at
              AND m.signal=CASE WHEN i.kind='fuel' THEN 'fuel' ELSE 'mechanical' END
        """).use {
            it.setInt(1, id)
            it.executeUpdate() == 1
        }
        return if (!cleared) group else group.copy(members = group.members.map {
            if (it.id == incident.member) it.copy(signal = null, reported = null) else it
        })
    }
}
