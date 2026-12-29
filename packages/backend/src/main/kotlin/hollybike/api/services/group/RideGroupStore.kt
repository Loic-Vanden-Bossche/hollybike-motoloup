package hollybike.api.services.group

import hollybike.api.services.waitlist.Registration
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.event.participation.EEventRole
import hollybike.api.types.user.EUserStatus
import org.jetbrains.exposed.v1.core.Table
import org.jetbrains.exposed.v1.core.eq
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.deleteWhere
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import org.jetbrains.exposed.v1.jdbc.update
import java.sql.Connection
import kotlin.time.Clock
import kotlin.time.Instant

// Leaving a ride is a soft delete in HollyBike. Clear both ends of a
// pairing in the same transaction, before that membership can be reused.
internal object RideSeats : Table("event_ride_members") {
    val participation = integer("participation")
    val pilot = integer("pilot").nullable()

    fun forget(id: Int) {
        update({ pilot eq id }) { it[pilot] = null }
        deleteWhere { participation eq id }
    }
}

internal class RideSession(
    val event: Int,
    val group: RideGroup,
    val participants: Map<Int, Int>,
    val muted: Set<Int>,
    val timing: RideTiming,
    val coordination: CoordinationState = CoordinationState(),
) {
    val end get() = timing.finish
    val caller = group.members.first { it.id == group.self }
    val participation = participants.getValue(group.self)

    fun branch(member: Int) = coordination.branches.find { member in it.members }

    val mealOnly = coordination.volunteer == caller.id && !caller.organizer && branch(caller.id) == null

    fun allowedStep(member: RideMember, step: Int, activity: String, manage: Boolean = true): Boolean {
        if (manage && member.organizer) return true
        val b = branch(member.id)
        if (b == null && member.id == coordination.volunteer && !member.organizer) return false
        if (b != null && (b.activity == "moto") != (activity == "moto")) return false
        if (coordination.branches.none { it.step == step }) return true
        return b?.step == step && b.activity == activity && b.closed == null
    }

    fun recipients(
        pace: String? = null,
        exclude: Set<Int> = emptySet(),
        eligible: (RideMember) -> Boolean = { true },
    ) = group.members.filter {
        it.id != caller.id && it.id !in muted && it.id !in exclude && (pace == null || it.pace == pace) && eligible(it)
    }.map { it.id }
}

internal fun Connection.ensureRideMember(id: Int) {
    prepareStatement("INSERT INTO event_ride_members(participation) VALUES (?) ON CONFLICT DO NOTHING").use {
        it.setInt(1, id)
        it.executeUpdate()
    }
}

// Only a draft created by reusing a voyage is restricted here. A soft membership
// left over from an earlier publication does not grant access while it is a draft.
internal fun Connection.templateDraft(event: Int): Boolean = prepareStatement(
    "SELECT from_template FROM event_voyages WHERE event=?"
).use {
    it.setInt(1, event)
    it.executeQuery().use { r -> r.next() && r.getBoolean(1) }
}

internal fun Connection.rideSession(event: Int, user: Int, edit: Boolean, includeClosed: Boolean = false): RideSession {
    // Serialize edits per event, including transfers of a role between two riders.
    val lock = if (edit) " FOR UPDATE OF e" else ""
    val (phase, timing, now) = prepareStatement("""
        SELECT e.status, e.start_date_time, e.end_date_time, e.ride_original_finish
        FROM events e
        JOIN event_participations p ON p.event = e.id_event AND p.is_joined
        JOIN users u ON u.id_user = p."user" AND u.association = e.association
        WHERE e.id_event = ? AND u.id_user = ? AND u.status = ?
    """.trimIndent() + lock).use { stmt ->
        stmt.setInt(1, event)
        stmt.setInt(2, user)
        stmt.setInt(3, EUserStatus.Enabled.value)
        stmt.executeQuery().use { rs ->
            if (!rs.next()) throw GroupDenied()
            val timing = rs.rideTiming()
            val now = Clock.System.now()
            val phase = EEventStatus.at(EEventStatus[rs.getInt(1)], Instant.fromEpochMilliseconds(timing.start),
                Instant.fromEpochMilliseconds(timing.finish), now)
            Triple(phase, timing, now)
        }
    }
    if (!includeClosed && (phase == EEventStatus.Finished || phase == EEventStatus.Cancelled)) throw GroupDenied()
    // Read the caller's consent after acquiring the event lock. A transaction
    // we just waited for may have revoked or renewed it.
    var currentTiming = timing
    val participants = mutableMapOf<Int, Int>()
    val members = mutableListOf<RideMember>()
    val muted = mutableSetOf<Int>()
    val guard = if (edit) " FOR SHARE OF p,u" else ""
    prepareStatement("""
        SELECT p.id_participation, u.id_user, u.username, p.role,
               r.pace, r.duty, r.pilot, r.attendance, r.arrival, r.signal, r.reported, r.board_muted, r.extra_from, r.extra_until
        FROM event_participations p
        JOIN events e ON p.event = e.id_event
        JOIN users u ON u.id_user = p."user" AND u.association = e.association
        LEFT JOIN event_ride_members r ON r.participation = p.id_participation
        WHERE p.event = ? AND p.is_joined AND u.status = ?
        ORDER BY u.username, u.id_user
    """.trimIndent() + guard).use { stmt ->
        stmt.setInt(1, event)
        stmt.setInt(2, EUserStatus.Enabled.value)
        stmt.executeQuery().use { rs ->
            while (rs.next()) {
                val id = rs.getInt(2)
                participants[id] = rs.getInt(1)
                if (rs.getBoolean(12)) muted.add(id)
                if (id == user) currentTiming = timing.withConsent(rs)
                members.add(RideMember(
                    id, rs.getString(3), rs.getInt(4) == EEventRole.Organizer.value,
                    rs.getString(5) ?: "main", rs.getString(6) ?: "rider",
                    rs.getObject(7) as Int?, rs.getString(8) ?: "pending", rs.getObject(9) as Long?,
                    if (phase == EEventStatus.Now) rs.getString(10) else null,
                    if (phase == EEventStatus.Now) rs.getObject(11) as Long? else null,
                ))
            }
        }
    }
    if (user !in participants) throw GroupDenied()
    val ids = participants.entries.associate { it.value to it.key }
    val coordination = readCoordination(event)
    val organizer = members.any { it.id == user && it.organizer }
    if (phase == EEventStatus.Pending && !organizer && templateDraft(event)) throw GroupDenied()
    val time = now.toEpochMilliseconds()
    val departures = coordination.branches.filter { organizer || user in it.members }
        .flatMap { b -> b.members.map { it to b } }.toMap()
    val original = RideGroup(user, phase, timing.start, time, members.map { member ->
        val b = departures[member.id]
        val duty = b?.let {
            when (member.id) {
                coordination.activeLead(it, time) -> "lead"
                it.sweep -> "sweep"
                else -> "rider"
            }
        }
        member.copy(pilot = ids[member.pilot], branch = b?.id, branchDuty = duty)
    }, timing.finish,
        timing.originalFinish, currentTiming.sharingUntil)
    return RideSession(event, original, participants, muted, currentTiming, coordination)
}

internal class RideGroupStore(private val db: Database) {
    fun group(event: Int, user: Int, change: GroupChange? = null): RideGroup = transaction(db) {
        val sql = connection.connection as Connection
        val session = sql.rideSession(event, user, change != null)
        val original = session.group
        val participants = session.participants
        if (session.mealOnly) {
            if (change != null) throw GroupDenied()
            return@transaction original.copy(members = listOf(session.caller))
        }
        if (change == null) return@transaction original
        val updated = original.change(change)
        if (change.action == "assign") {
            for (member in updated.members) {
                val b = session.branch(member.id)
                if (b != null && member.pace != b.pace) throw GroupConflict()
                if (member.pilot != null && (session.branch(member.pilot)?.id != b?.id ||
                        b != null && (member.id == b.lead || member.id == b.sweep || b.activity != "moto"))) {
                    throw GroupConflict()
                }
            }
        }
        sql.prepareStatement("""
            INSERT INTO event_ride_members (participation, pace, duty, pilot, attendance, arrival, signal, reported)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT (participation) DO UPDATE SET pace = excluded.pace, duty = excluded.duty,
              pilot = excluded.pilot, attendance = excluded.attendance, arrival = excluded.arrival,
              signal = excluded.signal, reported = excluded.reported
        """.trimIndent()).use { stmt ->
            for ((i, member) in updated.members.withIndex()) {
                if (member == original.members[i]) continue
                stmt.setInt(1, participants.getValue(member.id))
                stmt.setString(2, member.pace)
                stmt.setString(3, member.duty)
                stmt.setObject(4, member.pilot?.let(participants::getValue))
                stmt.setString(5, member.attendance)
                stmt.setObject(6, member.arrival)
                stmt.setString(7, member.signal)
                stmt.setObject(8, member.reported)
                stmt.addBatch()
            }
            stmt.executeBatch()
        }
        if (change.action == "assign" && Registration.lock(sql, event)?.checkGroup() != true) throw GroupConflict()
        updated
    }
}
