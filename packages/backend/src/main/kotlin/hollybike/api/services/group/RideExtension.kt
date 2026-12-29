package hollybike.api.services.group

import hollybike.api.types.association.EAssociationsStatus
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.user.EUserStatus
import java.sql.Connection
import java.sql.ResultSet
import java.time.LocalDateTime
import java.time.ZoneOffset.UTC
import kotlin.time.Instant

internal data class RideTiming(
    val start: Long,
    val finish: Long,
    val originalFinish: Long,
    val extraFrom: Long? = null,
    val extraUntil: Long? = null,
) {
    val sharingUntil get() = minOf(finish, extraUntil ?: originalFinish)

    fun permits(fix: Long, now: Long, joined: Long): Boolean =
        fix >= maxOf(start, joined, extraFrom ?: start) && fix <= now && now < sharingUntil

    fun changed(change: BoardChange, now: Long, organizer: Boolean): RideTiming {
        if (now < start || now >= finish || requireNotNull(change.expectedFinish) != finish) throw GroupConflict()
        return when (change.action) {
            "extend" -> {
                if (!organizer) throw GroupDenied()
                val minutes = requireNotNull(change.minutes)
                require(minutes == 30 || minutes == 60)
                val end = finish + minutes * 60_000L
                if (end <= finish || end - originalFinish > 180 * 60_000L) throw GroupConflict()
                copy(finish = end)
            }
            "allowExtra" -> {
                if (finish <= originalFinish) throw GroupConflict()
                if (!requireNotNull(change.value)) copy(extraFrom = null, extraUntil = null)
                else {
                    // A late renewal must never make the preceding gap visible,
                    // including after another extension or duplicate acceptance.
                    val from = if (now >= sharingUntil) now else extraFrom ?: start
                    copy(extraFrom = from, extraUntil = finish)
                }
            }
            else -> throw IllegalArgumentException()
        }
    }
}

private fun ResultSet.utcMillis(key: String) = getObject(key, LocalDateTime::class.java)?.toInstant(UTC)?.toEpochMilli()

internal fun ResultSet.rideTiming(): RideTiming {
    val start = requireNotNull(utcMillis("start_date_time"))
    val finish = utcMillis("end_date_time") ?: start + 4 * 3_600_000L
    return RideTiming(start, finish, getObject("ride_original_finish") as Long? ?: finish)
}

internal fun RideTiming.withConsent(row: ResultSet) = copy(
    extraFrom = row.getObject("extra_from") as Long?, extraUntil = row.getObject("extra_until") as Long?,
)

internal fun Connection.maySharePosition(event: Int, user: Int, fix: Instant, now: Instant): Boolean {
    if (fix > now) return false
    return prepareStatement("""
        SELECT e.start_date_time, e.end_date_time, e.ride_original_finish, m.extra_from, m.extra_until, p.joined_date_time
        FROM events e JOIN associations a ON a.id_association=e.association
        JOIN event_participations p ON p.event=e.id_event AND p.is_joined
        JOIN users u ON u.id_user=p."user" AND u.association=e.association
        LEFT JOIN event_ride_members m ON m.participation=p.id_participation
        WHERE e.id_event=? AND u.id_user=? AND u.status=? AND a.status=? AND e.status IN (?,?)
        AND NOT EXISTS (SELECT 1 FROM ride_coordination c WHERE c.event=e.id_event AND c.meal_only=u.id_user)
    """).use {
        it.setInt(1, event)
        it.setInt(2, user)
        it.setInt(3, EUserStatus.Enabled.value)
        it.setInt(4, EAssociationsStatus.Enabled.value)
        it.setInt(5, EEventStatus.Scheduled.value)
        it.setInt(6, EEventStatus.Now.value)
        it.executeQuery().use { rows ->
            rows.next() && rows.rideTiming().withConsent(rows).permits(
                fix.toEpochMilliseconds(), now.toEpochMilliseconds(), requireNotNull(rows.utcMillis("joined_date_time")),
            )
        }
    }
}

internal fun Connection.updateRideTiming(session: RideSession, change: BoardChange): RideTiming {
    if (session.group.phase != EEventStatus.Now) throw GroupDenied()
    val timing = session.timing.changed(change, session.group.now, session.caller.organizer)
    if (change.action == "extend") {
        prepareStatement("""
            UPDATE events SET ride_original_finish=?, end_date_time=?,
                update_date_time=greatest(now() AT TIME ZONE 'UTC',update_date_time+interval '1 millisecond')
            WHERE id_event=? AND coalesce(end_date_time,start_date_time+interval '4 hours') > clock_timestamp() AT TIME ZONE 'UTC'
        """).use {
            it.setLong(1, timing.originalFinish)
            it.setObject(2, LocalDateTime.ofInstant(java.time.Instant.ofEpochMilli(timing.finish), UTC))
            it.setInt(3, session.event)
            if (it.executeUpdate() == 0) throw GroupConflict()
        }
        // A schedule change is independent of the member's conversation mute.
        notifyBoard(this, session.event, session.participants.keys - session.group.self, "extension")
    } else {
        ensureRideMember(session.participation)
        prepareStatement("UPDATE event_ride_members SET extra_from=?,extra_until=? WHERE participation=?").use {
            it.setObject(1, timing.extraFrom)
            it.setObject(2, timing.extraUntil)
            it.setInt(3, session.participation)
            it.executeUpdate()
        }
    }
    return timing
}

internal fun Connection.resetRideTiming(event: Int) {
    prepareStatement("DELETE FROM difficulty_links WHERE event=?").use {
        it.setInt(1, event)
        it.executeUpdate()
    }
    prepareStatement("UPDATE events SET ride_original_finish=NULL WHERE id_event=? AND ride_original_finish IS NOT NULL").use {
        it.setInt(1, event)
        it.executeUpdate()
    }
    prepareStatement("""
        UPDATE event_ride_members m SET extra_from=NULL, extra_until=NULL FROM event_participations p
        WHERE p.id_participation=m.participation AND p.event=? AND m.extra_until IS NOT NULL
    """).use {
        it.setInt(1, event)
        it.executeUpdate()
    }
    prepareStatement("UPDATE ride_incidents SET lat=NULL, lon=NULL, expires_at=NULL WHERE event=? AND expires_at IS NOT NULL").use {
        it.setInt(1, event)
        it.executeUpdate()
    }
}
