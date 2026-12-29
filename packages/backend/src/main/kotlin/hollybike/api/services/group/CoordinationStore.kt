package hollybike.api.services.group

import hollybike.api.services.notifications.settings
import hollybike.api.services.club.leaveClubActivities
import hollybike.api.types.event.Difficulty
import hollybike.api.types.event.EEventStatus
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.math.roundToInt

internal fun Connection.readCoordination(event: Int): CoordinationState =
    prepareStatement("SELECT document FROM ride_coordination WHERE event=?").use {
        it.setInt(1, event)
        it.executeQuery().use { rows ->
            if (rows.next()) Json.decodeFromString<CoordinationState>(rows.getString(1)) else CoordinationState()
        }
    }

private fun Connection.storeCoordination(event: Int, state: CoordinationState, mealOnly: Int?) {
    prepareStatement("""
        INSERT INTO ride_coordination(event, document, meal_only) VALUES (?, CAST(? AS JSONB), ?)
        ON CONFLICT(event) DO UPDATE SET document=EXCLUDED.document, meal_only=EXCLUDED.meal_only
    """).use {
        it.setInt(1, event)
        it.setString(2, Json.encodeToString(state))
        it.setObject(3, mealOnly)
        it.executeUpdate()
    }
}

// A passenger follows the pilot's existing departure. Do not silently transfer
// an agreement attached to an earlier crew or let the old head count stand.
internal fun Connection.joinCrew(event: Int, pilot: Int, passenger: Int, now: Long) {
    val state = readCoordination(event)
    val branch = state.branches.singleOrNull { pilot in it.members } ?: return
    if (branch.activity != "moto" || branch.closed != null || state.requests.any {
            pilot in it.members && (it.until == null || it.until > now)
        }) throw hollybike.api.services.waitlist.WaitConflict("Vérifiez le départ du pilote avant de confirmer.")
    val updated = state.copy(
        version = state.version + 1, updated = now,
        branches = state.branches.map { b ->
            if (b.id != branch.id) b else b.copy(
                members = b.members + passenger, updated = now,
                ready = if (b.ready == "pending") "pending" else "review",
                reason = "Un passager a rejoint le départ",
            )
        },
    )
    val mealOnly = prepareStatement("SELECT meal_only FROM ride_coordination WHERE event=?").use {
        it.setInt(1, event)
        it.executeQuery().use { r -> if (r.next()) r.getObject(1) as Int? else null }
    }
    storeCoordination(event, updated, mealOnly)
}

// Leaving an event is a soft delete; do not restore roles, consents or
// access to past incident coordinates if the same person joins again.
internal fun Connection.leaveCoordination(event: Int, member: Int, participation: Int) {
    leaveClubActivities(event, member)
    prepareStatement("DELETE FROM ride_incident_recipients WHERE participation=?").use {
        it.setInt(1, participation)
        it.executeUpdate()
    }
    val state = readCoordination(event)
    if (state.version == 0) return
    val cleared = state.copy(
        version = state.version + 1,
        volunteer = state.volunteer?.takeUnless { it == member },
        branches = state.branches.map { b ->
            if (member !in b.members) b else b.copy(
                lead = if (b.lead == member) 0 else b.lead,
                sweep = b.sweep?.takeUnless { it == member },
                members = b.members - member,
            )
        },
        marks = state.marks.filter { it.member != member },
        requests = state.requests.filter { member !in it.members && member !in it.pending },
    )
    storeCoordination(event, cleared, cleared.volunteer?.takeUnless { id -> cleared.branches.any { id in it.members } })
}

internal class CoordinationStore(private val db: Database) {
    fun load(event: Int, user: Int, change: CoordinationChange?): Coordination = transaction(db) {
        val sql = connection.connection as Connection
        if (change == null) sql.createStatement().use {
            it.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY")
        }
        val s = sql.rideSession(event, user, change != null)
        if (s.group.phase == EEventStatus.Pending && !s.caller.organizer) throw GroupDenied()
        val stop = RollCall(sql, s).list().firstOrNull()
        val steps = sql.stepsFor(event, change != null)
        val engine = CoordinationEngine(s.group, steps, stop, s.coordination)
        if (change != null) {
            if (s.mealOnly) throw GroupDenied()
            engine.apply(change)
            val state = engine.state
            val mealOnly = state.volunteer?.takeUnless { id ->
                state.branches.any { id in it.members } || s.group.members.any { it.id == id && it.organizer }
            }
            sql.storeCoordination(event, state, mealOnly)
            sql.syncPaces(s, state)
            sql.syncStop(s, state, stop, change)
            val recipients = s.recipients { it.id in engine.notify && (it.id != mealOnly || change.action == "meeting") }
            notifyBoard(sql, event, recipients, "coordination")
        }
        val (text, updated) = sql.briefing(s, engine.state, stop?.at ?: 0)
        if (change != null && stop != null && !stop.closed) {
            CoordinationEngine(s.group, steps, RollCall(sql, s).list().firstOrNull(), engine.state).view(text, updated)
        } else engine.view(text, updated)
    }

    private fun Connection.stepsFor(event: Int, lock: Boolean) = prepareStatement("""
        SELECT s.id_event_journey_step, s.activity, j.total_distance, j.total_elevation_gain, s.difficulty,
            concat(s.xmin, '/', j.xmin, '/', p.version, '/', p.state)
        FROM event_journey_steps s JOIN events e ON e.id_event=s.event
        JOIN journeys j ON j.id_journey=s.journey AND j.association=e.association
        LEFT JOIN ride_plans p ON p.step=s.id_event_journey_step
        WHERE s.event=?
    """ + if (lock) " FOR SHARE OF s,j" else "").use {
        it.setInt(1, event)
        it.executeQuery().use { rows -> buildMap {
            while (rows.next()) {
                val id = rows.getInt(1)
                val effort = rows.getString(5)?.let { Json.decodeFromString<Difficulty>(it).effort }
                put(id, CoordinationStep(id, rows.getString(2), rows.getObject(3) as Int?,
                    (rows.getObject(4) as? Number)?.toDouble()?.roundToInt(), effort, rows.getString(6)))
            }
        } }
    }

    private fun Connection.syncPaces(s: RideSession, state: CoordinationState) {
        val riders = s.group.members.associateBy { it.id }
        // Keep the existing pace-targeted messages consistent without granting
        // a departure leader global duties in the legacy group editor.
        prepareStatement("""
            INSERT INTO event_ride_members(participation, pace) VALUES (?,?)
            ON CONFLICT(participation) DO UPDATE SET pace=EXCLUDED.pace
        """).use { statement ->
            for (b in state.branches) for (member in b.members) {
                if (riders.getValue(member).pace == b.pace) continue
                statement.setInt(1, s.participants.getValue(member))
                statement.setString(2, b.pace)
                statement.addBatch()
            }
            statement.executeBatch()
        }
    }

    private fun Connection.syncStop(s: RideSession, state: CoordinationState, stop: RideStop?, c: CoordinationChange) {
        if (stop == null || stop.closed) return
        val changes = when (c.action) {
            "mark" -> mapOf(s.caller.id to if (c.state == "pause") "meet" else requireNotNull(c.state))
            "detach" -> state.requests.last().members.associateWith { "meet" }
            "rejoin" -> s.coordination.requests.first { it.id == c.id }.members.associateWith { "here" }
            "answer", "choose" -> state.branches.flatMap { b ->
                val before = s.coordination.branches.find { it.id == b.id }
                b.members.filter { before == null || it !in before.members }
            }.associateWith { "meet" }
            else -> return
        }
        for ((member, mark) in changes) {
            val b = state.branches.find { member in it.members } ?: continue
            if (stop.step != null && stop.step != b.step && stop.step != state.commonStep) continue
            val participation = s.participants.getValue(member)
            ensureRideMember(participation)
            prepareStatement("""
                INSERT INTO ride_marks(stop,participation,state,marked_at) VALUES (?,?,?,?)
                ON CONFLICT(stop,participation) DO UPDATE SET state=EXCLUDED.state, marked_at=EXCLUDED.marked_at,
                    version=ride_marks.version+1
            """).use {
                it.setInt(1, stop.id)
                it.setInt(2, participation)
                it.setString(3, mark)
                it.setLong(4, s.group.now)
                it.executeUpdate()
            }
        }
    }

    private fun Connection.briefing(s: RideSession, state: CoordinationState, since: Long): Pair<String, Long> {
        val zone = prepareStatement("SELECT settings FROM notification_preferences WHERE member=?").use {
            it.setInt(1, s.caller.id)
            it.executeQuery().use { rows -> (if (rows.next()) rows.getString(1) else null).settings().zone }
        }
        val clock = DateTimeFormatter.ofPattern("HH 'h' mm").withZone(ZoneId.of(zone))
        val lines = mutableListOf<String>()
        val mine = state.branches.find { s.caller.id in it.members }
        var updated = 0L
        fun add(time: Long, line: String) {
            if (time <= since) return
            lines += line
            updated = maxOf(updated, time)
        }
        if (state.meeting != null && state.at != null) {
            add(state.meetingUpdated, "Rendez-vous à ${state.meeting} à ${clock.format(Instant.ofEpochMilli(state.at))}.")
        }
        if (mine != null && mine.updated != null) {
            val line = when {
                mine.closed != null -> "Accès fermé. ${mine.closed}."
                mine.ready == "go" -> "Départ confirmé pour ${mine.name}."
                mine.ready == "blocked" -> "Départ en attente pour ${mine.name}."
                else -> "${mine.name}. Départ à ${clock.format(Instant.ofEpochMilli(mine.depart))}. Jonction à ${mine.meeting}."
            }
            add(mine.updated, line)
        }
        prepareStatement("""
            SELECT p.step,p.version,p.meeting,p.published_at,j.activity FROM ride_plans p
            JOIN event_journey_steps j ON j.id_event_journey_step=p.step
            WHERE j.event=? AND p.state='published' AND p.published_at>? ORDER BY j.position
        """).use {
            it.setInt(1, s.event)
            it.setLong(2, since)
            it.executeQuery().use { rows ->
                while (rows.next()) {
                    val step = rows.getInt(1)
                    if (state.branches.any { b -> b.step == step } &&
                        (mine?.step != step || mine.closed != null || mine.activity != rows.getString(5))) continue
                    if (mine != null && (mine.activity == "moto") != (rows.getString(5) == "moto")) continue
                    add(rows.getLong(4), "Plan B version ${rows.getInt(2)}. ${rows.getString(3)}.")
                }
            }
        }
        prepareStatement("""
            SELECT body, COALESCE(edited_at, posted_at) AS changed
            FROM ride_posts WHERE event=? AND announcement AND (pace IS NULL OR pace=?)
            AND (departure IS NULL OR departure=?) AND COALESCE(edited_at, posted_at)>? ORDER BY changed DESC LIMIT 3
        """).use {
            it.setInt(1, s.event)
            it.setString(2, mine?.pace ?: s.caller.pace)
            it.setObject(3, mine?.id)
            it.setLong(4, since)
            it.executeQuery().use { rows ->
                while (rows.next()) add(rows.getLong(2), rows.getString(1).take(300))
            }
        }
        return lines.joinToString(" ").take(1500) to updated
    }
}
