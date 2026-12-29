package hollybike.api.services.group

import hollybike.api.types.event.EEventStatus
import kotlinx.serialization.Serializable
import java.sql.Connection

@Serializable
internal data class BoardStep(val id: Int, val name: String, val activity: String)

@Serializable
internal data class StopMark(
    val member: Int, val state: String, val version: Int,
    @kotlinx.serialization.Transient val recordedAt: Long? = null,
)

@Serializable
internal data class RideStop(
    val id: Int, val step: Int?, val name: String, val at: Long, val closed: Boolean, val marks: List<StopMark>,
)

internal fun RideMember.canMark(member: RideMember): Boolean =
    organizer || member.id == id || (member.pace == pace && duty in setOf("lead", "sweep"))

internal class RollCall(private val sql: Connection, private val session: RideSession) {
    fun steps(): List<BoardStep> = sql.prepareStatement("""
        SELECT s.id_event_journey_step, coalesce(nullif(trim(s.name), ''), j.name), s.activity
        FROM event_journey_steps s JOIN events e ON e.id_event=s.event
        JOIN journeys j ON j.id_journey=s.journey AND j.association=e.association
        WHERE s.event=? ORDER BY s.position
    """).use {
        it.setInt(1, session.event)
        it.executeQuery().use { rows -> buildList<BoardStep> {
            while (rows.next()) add(BoardStep(rows.getInt(1), rows.getString(2), rows.getString(3)))
        } }
    }

    fun list(): List<RideStop> {
        if (session.group.phase != EEventStatus.Now) return emptyList()
        val users = session.participants.entries.associate { it.value to it.key }
        return sql.prepareStatement("""
            SELECT s.id, s.step, s.name, s.opened_at, s.closed, m.participation, m.state, m.version, m.marked_at
            FROM ride_stops s LEFT JOIN ride_marks m ON m.stop=s.id
            WHERE s.event=? ORDER BY s.id DESC, m.participation
        """).use {
            it.setInt(1, session.event)
            it.executeQuery().use { rows -> buildList<RideStop> {
                var marks = mutableListOf<StopMark>()
                while (rows.next()) {
                    val id = rows.getInt(1)
                    if (lastOrNull()?.id != id) {
                        marks = mutableListOf()
                        add(RideStop(id, rows.getObject(2) as Int?, rows.getString(3),
                            rows.getLong(4), rows.getBoolean(5), marks))
                    }
                    val member = users[rows.getInt(6)] ?: continue
                    marks.add(StopMark(member, rows.getString(7), rows.getInt(8), rows.getObject(9) as Long?))
                }
            } }
        }
    }

    fun applyChange(change: BoardChange) {
        if (session.group.phase != EEventStatus.Now) throw GroupDenied()
        if (change.action == "mark") return mark(change)
        if (!session.caller.organizer) throw GroupDenied()
        when (change.action) {
            "startStop" -> {
                val name = change.body()
                require(name.length <= 100 && name.none(Char::isISOControl))
                if (change.step != null && steps().none { it.id == change.step }) throw GroupConflict()
                sql.prepareStatement("""
                    INSERT INTO ride_stops(event,step,name,opened_at) VALUES (?,?,?,?) ON CONFLICT DO NOTHING
                """).use {
                    it.setInt(1, session.event)
                    it.setObject(2, change.step)
                    it.setString(3, name)
                    it.setLong(4, session.group.now)
                    if (it.executeUpdate() == 0) throw GroupConflict()
                }
                notifyBoard(sql, session.event, session.recipients(), "stop")
            }
            "endStop" -> sql.prepareStatement("""
                UPDATE ride_stops SET closed=true WHERE event=? AND id=? AND NOT closed
            """).use {
                it.setInt(1, session.event)
                it.setInt(2, requireNotNull(change.id))
                if (it.executeUpdate() == 0) throw GroupConflict()
            }
            else -> throw IllegalArgumentException()
        }
    }

    // Version zero means that the phone has not seen a mark for this rider yet.
    // The event lock serializes marks with closure, duty transfers and departures.
    private fun mark(change: BoardChange) {
        val id = requireNotNull(change.id)
        val version = requireNotNull(change.version)
        val state = requireNotNull(change.state)
        require(version >= 0 && state in setOf("here", "pending", "left", "meet"))
        val target = requireNotNull(change.target)
        val member = session.group.members.find { it.id == target } ?: throw GroupConflict()
        val b = session.branch(member.id)
        val self = session.caller
        if (!self.organizer && self.id != member.id) {
            if (b == null) {
                if (session.branch(self.id) != null || !self.canMark(member)) throw GroupDenied()
            } else {
                val lead = session.coordination.activeLead(b, session.group.now)
                if (self.id != lead && self.id != b.sweep) throw GroupDenied()
            }
        }
        if (state == "here" && session.coordination.requests.any { it.kind == "detach" && member.id in it.members }) {
            throw GroupConflict()
        }
        sql.prepareStatement("SELECT id FROM ride_stops WHERE event=? AND id=? AND NOT closed").use {
            it.setInt(1, session.event)
            it.setInt(2, id)
            it.executeQuery().use { rows -> if (!rows.next()) throw GroupConflict() }
        }
        val participation = session.participants.getValue(target)
        sql.ensureRideMember(participation)
        val query = if (version == 0)
            "INSERT INTO ride_marks(state, marked_at, stop, participation) VALUES (?,?,?,?) ON CONFLICT DO NOTHING"
        else "UPDATE ride_marks SET state=?, marked_at=?, version=version+1 WHERE stop=? AND participation=? AND version=?"
        sql.prepareStatement(query).use {
            it.setString(1, state)
            it.setLong(2, session.group.now)
            it.setInt(3, id)
            it.setInt(4, participation)
            if (version > 0) it.setInt(5, version)
            if (it.executeUpdate() == 0) throw GroupConflict()
        }
    }
}
