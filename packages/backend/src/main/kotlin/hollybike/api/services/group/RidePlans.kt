package hollybike.api.services.group

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.sql.Connection

@Serializable
internal data class RidePlan(
    val step: Int, val version: Int, val meeting: String, val extraMeters: Int, val extraSeconds: Int,
    val pauses: Int, val state: String, val confirmed: List<Int>, val activity: String,
)

// A replacement GPX can reuse the same storage path. Invalidate the version in
// the transaction that changes the base journey or its event-specific pauses.
internal fun Connection.invalidateRidePlans(journey: Int? = null, step: Int? = null) {
    require((journey == null) != (step == null))
    prepareStatement("""
        WITH withdrawn AS (
            UPDATE ride_plans p SET state='withdrawn', version=p.version+1, track=NULL
            FROM event_journey_steps s
            WHERE s.id_event_journey_step=p.step AND (s.journey=? OR p.step=?) AND p.state <> 'withdrawn'
            RETURNING p.step
        )
        DELETE FROM ride_plan_confirmations c USING withdrawn w WHERE c.step=w.step
    """).use {
        it.setObject(1, journey)
        it.setObject(2, step)
        it.executeUpdate()
    }
}

internal class RidePlans(private val sql: Connection, private val session: RideSession) {
    fun list(): List<RidePlan> {
        val users = session.participants.entries.associate { it.value to it.key }
        return sql.prepareStatement("""
            SELECT p.step,p.version,p.meeting,p.extra_meters,p.extra_seconds,p.pauses,p.state,c.participation,s.activity
            FROM event_journey_steps s JOIN events e ON e.id_event=s.event
            JOIN journeys j ON j.id_journey=s.journey AND j.association=e.association
            JOIN ride_plans p ON p.step=s.id_event_journey_step
            LEFT JOIN ride_plan_confirmations c ON c.step=p.step
            WHERE s.event=? ORDER BY s.position, c.participation
        """).use {
            it.setInt(1, session.event)
            it.executeQuery().use { rows -> buildList<RidePlan> {
                var confirmed = mutableListOf<Int>()
                while (rows.next()) {
                    val step = rows.getInt(1)
                    if (!session.allowedStep(session.caller, step, rows.getString(9))) continue
                    if (lastOrNull()?.step != step) {
                        confirmed = mutableListOf()
                        add(RidePlan(step, rows.getInt(2), rows.getString(3), rows.getInt(4),
                            rows.getInt(5), rows.getInt(6), rows.getString(7), confirmed, rows.getString(9)))
                    }
                    users[rows.getInt(8)]?.let { confirmed.add(it) }
                }
            } }
        }
    }

    fun download(step: Int, version: Int): PlanTrack = sql.prepareStatement("""
        SELECT p.track, s.activity FROM ride_plans p
        JOIN event_journey_steps s ON s.id_event_journey_step=p.step
        JOIN events e ON e.id_event=s.event
        JOIN journeys j ON j.id_journey=s.journey AND j.association=e.association
        WHERE s.event=? AND p.step=? AND p.version=? AND p.state <> 'withdrawn'
    """).use {
        it.setInt(1, session.event)
        it.setInt(2, step)
        it.setInt(3, version)
        it.executeQuery().use { rows ->
            if (!rows.next()) throw GroupConflict()
            if (!session.allowedStep(session.caller, step, rows.getString(2))) throw GroupDenied()
            Json.decodeFromString<PlanTrack>(rows.getString(1))
        }
    }

    private fun prepare(step: Int, change: BoardChange) {
        val meeting = requireNotNull(change.meeting).trim()
        require(meeting.length in 1..140 && meeting.none(Char::isISOControl))
        val meters = requireNotNull(change.extraMeters)
        val seconds = requireNotNull(change.extraSeconds)
        require(meters in -MAX_ROUTE_METERS..MAX_ROUTE_METERS && seconds in -MAX_ROUTE_SECONDS..MAX_ROUTE_SECONDS)
        val track = requireNotNull(change.track)
        track.validate()
        val payload = Json.encodeToString(track)
        require(payload.encodeToByteArray().size <= MAX_PLAN_BYTES)
        sql.prepareStatement("""
            INSERT INTO ride_plans(step,version,meeting,extra_meters,extra_seconds,pauses,state,track)
            VALUES (?,1,?,?,?,?,'prepared',?)
            ON CONFLICT (step) DO UPDATE SET version=ride_plans.version+1, meeting=excluded.meeting,
                extra_meters=excluded.extra_meters, extra_seconds=excluded.extra_seconds,
                pauses=excluded.pauses, state='prepared', track=excluded.track
        """).use {
            it.setInt(1, step)
            it.setString(2, meeting)
            it.setInt(3, meters)
            it.setInt(4, seconds)
            it.setInt(5, track.schedule.count { stop -> stop.pause > 0 })
            it.setString(6, payload)
            it.executeUpdate()
        }
        sql.prepareStatement("DELETE FROM ride_plan_confirmations WHERE step=?").use {
            it.setInt(1, step)
            it.executeUpdate()
        }
    }

    fun applyChange(change: BoardChange) {
        if (change.action != "confirmPlan" && !session.caller.organizer) throw GroupDenied()
        val step = requireNotNull(change.step)
        val version = requireNotNull(change.version)
        // The event lock serializes edits; this additional lock prevents a base
        // journey replacement racing with preparation or confirmation.
        val activity = sql.prepareStatement("""
            SELECT s.activity FROM event_journey_steps s JOIN events e ON e.id_event=s.event
            JOIN journeys j ON j.id_journey=s.journey AND j.association=e.association
            WHERE s.event=? AND s.id_event_journey_step=? FOR SHARE OF s,j
        """).use {
            it.setInt(1, session.event)
            it.setInt(2, step)
            it.executeQuery().use { rows ->
                if (!rows.next()) throw GroupConflict()
                val activity = rows.getString(1)
                if (change.action == "preparePlan") require(change.track?.activity == activity)
                if (change.action == "confirmPlan" &&
                    !session.allowedStep(session.caller, step, activity, manage = false)) throw GroupDenied()
                activity
            }
        }
        val plan = list().find { it.step == step }
        if ((plan?.version ?: 0) != version) throw GroupConflict()
        when (change.action) {
            "preparePlan" -> prepare(step, change)
            "publishPlan" -> {
                if (plan?.state != "prepared") throw GroupConflict()
                sql.prepareStatement("UPDATE ride_plans SET state='published', published_at=? WHERE step=?").use {
                    it.setLong(1, session.group.now)
                    it.setInt(2, step)
                    it.executeUpdate()
                }
            }
            "withdrawPlan" -> {
                if (plan == null || plan.state == "withdrawn") throw GroupConflict()
                sql.invalidateRidePlans(step = step)
            }
            "confirmPlan" -> {
                if (plan?.state != "published") throw GroupConflict()
                sql.ensureRideMember(session.participation)
                sql.prepareStatement("""
                    INSERT INTO ride_plan_confirmations(step,participation) VALUES (?,?) ON CONFLICT DO NOTHING
                """).use {
                    it.setInt(1, step)
                    it.setInt(2, session.participation)
                    it.executeUpdate()
                }
                return
            }
            else -> throw IllegalArgumentException()
        }
        notifyBoard(sql, session.event, session.recipients { session.allowedStep(it, step, activity, manage = false) }, "plan")
    }
}
