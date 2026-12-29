package hollybike.api.services.trip

import hollybike.api.services.group.templateDraft
import hollybike.api.services.voyage.updateVoyageDay
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.event.participation.EEventRole
import hollybike.api.types.user.EUserStatus
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import kotlin.time.Clock
import kotlin.time.Instant

internal class TripStore(private val db: Database) {
    fun plan(event: Int, user: Int, change: TripChange? = null): TripPlan = transaction(db) {
        val sql = connection.connection as Connection
        // Lock the event even for the first edit, before a trip row exists.
        val lock = if (change == null) "" else " FOR UPDATE OF e"
        val (from, to, phase) = sql.prepareStatement("""
            SELECT e.start_date_time, e.end_date_time, e.status
            FROM events e JOIN event_participations p ON p.event=e.id_event AND p.is_joined
            JOIN users u ON u.id_user=p."user" AND u.association=e.association
            WHERE e.id_event=? AND u.id_user=? AND u.status=?
        """.trimIndent() + lock).use {
            it.setInt(1, event)
            it.setInt(2, user)
            it.setInt(3, EUserStatus.Enabled.value)
            it.executeQuery().use { r ->
                if (!r.next()) throw TripDenied()
                val start = Instant.fromEpochMilliseconds(r.getTimestamp(1).time)
                val end = r.getTimestamp(2)?.let { t -> Instant.fromEpochMilliseconds(t.time) } ?: throw TripDenied()
                val status = EEventStatus.at(EEventStatus[r.getInt(3)], start, end, Clock.System.now())
                Triple(start.toEpochMilliseconds(), end.toEpochMilliseconds(), status)
            }
        }
        val members = linkedMapOf<String, String>()
        var self: String? = null
        var manager = false
        val guard = if (change == null) "" else " FOR SHARE OF p,u"
        sql.prepareStatement("""
            SELECT p.id_participation, p.joined_date_time, p.role, u.id_user, u.username
            FROM event_participations p JOIN events e ON p.event=e.id_event
            JOIN users u ON u.id_user=p."user" AND u.association=e.association
            WHERE p.event=? AND p.is_joined AND u.status=? ORDER BY u.username, u.id_user
        """.trimIndent() + guard).use {
            it.setInt(1, event)
            it.setInt(2, EUserStatus.Enabled.value)
            it.executeQuery().use { r ->
                while (r.next()) {
                    // Rejoining reuses the participation row, but not a former bed assignment.
                    val key = "${r.getInt(1)}-${r.getTimestamp(2).time}"
                    members[key] = r.getString(5)
                    if (r.getInt(4) == user) {
                        self = key
                        manager = r.getInt(3) == EEventRole.Organizer.value
                    }
                }
            }
        }
        if (self == null || phase == EEventStatus.Pending && !manager && sql.templateDraft(event)) throw TripDenied()
        if (change != null && (!manager || phase == EEventStatus.Finished || phase == EEventStatus.Cancelled)) {
            throw TripDenied()
        }
        val routes = sql.prepareStatement(
            "SELECT id_event_journey_step FROM event_journey_steps WHERE event=? ORDER BY position" +
                if (change == null) "" else " FOR SHARE"
        ).use {
            it.setInt(1, event)
            it.executeQuery().use { r -> buildSet { while (r.next()) add(r.getInt(1)) } }
        }
        var revision = 0
        val days = mutableListOf<TripDay>()
        sql.prepareStatement("SELECT revision, days FROM event_trips WHERE event=?").use {
            it.setInt(1, event)
            it.executeQuery().use { r ->
                if (r.next()) {
                    revision = r.getInt(1)
                    for (day in Json.decodeFromString<List<TripDay>>(r.getString(2))) {
                        val rooms = day.rooms.map { room -> room.copy(guests = room.guests.filter { it in members }) }
                            .filter { it.guests.isNotEmpty() }
                        days.add(day.identified().copy(steps = routes.filter { it in day.steps }, rooms = rooms))
                    }
                }
            }
        }
        if (change != null) {
            if (change.revision != revision) throw TripConflict()
            val previous = days.firstOrNull { it.date == change.date }
            val found = previous != null
            if (previous != null) days.remove(previous)
            // Clients may omit the ID. They may never choose a new one or re-use a deleted day.
            val day = change.day?.copy(id = previous?.id ?: (revision + 1))
            if (day == null) {
                require(found)
            } else {
                require(found || day.date == change.date)
                day.validate(from, to, members.keys, routes)
                require(days.none { other ->
                    other.date == day.date || other.steps.any { it in day.steps } ||
                        (day.start < other.finish && day.finish > other.start)
                })
                days.add(day.copy(steps = routes.filter { it in day.steps }))
                days.sortBy { it.date }
            }
            if (previous != null) sql.updateVoyageDay(event, previous, day, to, change.confirmRemoval)
            revision++
            sql.prepareStatement("""
                INSERT INTO event_trips(event,revision,days) VALUES(?,?,?)
                ON CONFLICT(event) DO UPDATE SET revision=excluded.revision, days=excluded.days
            """).use {
                it.setInt(1, event)
                it.setInt(2, revision)
                it.setString(3, Json.encodeToString(days))
                it.executeUpdate()
            }
        }
        val visible = if (manager) days else days.map { day ->
            day.copy(rooms = day.rooms.filter { self in it.guests })
        }
        val guests = visible.flatMap { day -> day.rooms.flatMap { it.guests } }.toSet()
        TripPlan(revision, user, manager, if (manager) members else members.filterKeys { it in guests }, visible)
    }
}
