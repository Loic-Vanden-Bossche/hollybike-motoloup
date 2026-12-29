package hollybike.api.services.fuel

import hollybike.api.types.event.EEventStatus
import hollybike.api.types.user.EUserStatus
import kotlinx.serialization.Serializable
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import kotlin.time.Clock
import kotlin.time.Instant

// Distances in metres, after reserving the rider's chosen margin. Reach is
// the furthest kilometre on this stage, not a rider's position or tank level.
@Serializable
internal data class RangeRequest(
    val stepId: Int, val action: String = "read",
    val reach: Int? = null, val full: Int? = null, val fuel: String? = null,
) {
    fun valid() = stepId > 0 && when (action) {
        "read", "clear" -> reach == null && full == null && fuel == null
        "share" -> reach != null && reach in 0..10_000_000 && full != null && full in 1000..2_000_000 &&
            fuel in setOf("SP98", "SP95", "E10", "E85", "Gazole", "GPLc")
        else -> false
    }
}

@Serializable
internal data class GroupRange(
    val sharing: Boolean,
    val others: Int,
    val reach: Int?,
    val full: Int?,
    val fuels: List<String>,
)

internal class FuelRangeStore(private val db: Database) {
    fun update(userId: Int, request: RangeRequest): GroupRange? = transaction(db) {
        require(request.valid())
        val con = connection.connection as Connection
        val member = con.prepareStatement("""
            SELECT p.id_participation, e.status, e.start_date_time, e.end_date_time
            FROM event_journey_steps s
            JOIN events e ON e.id_event = s.event
            JOIN event_participations p ON p.event = e.id_event AND p.is_joined
            JOIN users u ON u.id_user = p."user" AND u.association = e.association
            WHERE s.id_event_journey_step = ? AND s.is_current AND u.id_user = ? AND u.status = ?
                AND s.activity='moto' AND NOT EXISTS (
                    SELECT 1 FROM ride_coordination c WHERE c.event=e.id_event AND c.meal_only=u.id_user
                )
            FOR SHARE OF p, s, e
        """.trimIndent()).use { stmt ->
            stmt.setInt(1, request.stepId)
            stmt.setInt(2, userId)
            stmt.setInt(3, EUserStatus.Enabled.value)
            stmt.executeQuery().use { rs ->
                if (!rs.next()) return@transaction null
                val status = EEventStatus.at(
                    EEventStatus[rs.getInt(2)],
                    Instant.fromEpochMilliseconds(rs.getTimestamp(3).time),
                    rs.getTimestamp(4)?.let { Instant.fromEpochMilliseconds(it.time) },
                    Clock.System.now(),
                )
                if (status != EEventStatus.Now) return@transaction null
                rs.getInt(1)
            }
        }
        when (request.action) {
            "clear" -> con.prepareStatement(
                "DELETE FROM fuel_range_shares WHERE participation = ? AND step = ?"
            ).use {
                it.setInt(1, member)
                it.setInt(2, request.stepId)
                it.executeUpdate()
            }
            "share" -> con.prepareStatement("""
                INSERT INTO fuel_range_shares (participation, step, reach_m, full_m, fuel)
                VALUES (?, ?, ?, ?, ?)
                ON CONFLICT (participation) DO UPDATE SET step = excluded.step,
                    reach_m = excluded.reach_m, full_m = excluded.full_m, fuel = excluded.fuel, shared_at = NOW()
            """.trimIndent()).use {
                it.setInt(1, member)
                it.setInt(2, request.stepId)
                it.setInt(3, requireNotNull(request.reach))
                it.setInt(4, requireNotNull(request.full))
                it.setString(5, request.fuel)
                it.executeUpdate()
            }
        }
        // Exclude the caller from the minima. The phone can then immediately
        // recalculate its own range without writing GPS fixes to the server.
        con.prepareStatement("""
            SELECT r.participation, r.reach_m, r.full_m, r.fuel
            FROM fuel_range_shares r
            JOIN event_participations p ON p.id_participation = r.participation AND p.is_joined
            JOIN event_journey_steps s ON s.id_event_journey_step = r.step AND s.event = p.event
            JOIN events e ON e.id_event = p.event
            JOIN users u ON u.id_user = p."user" AND u.association = e.association
            WHERE r.step = ? AND u.status = ? AND r.shared_at >= p.joined_date_time
                AND r.shared_at >= s.update_date_time AND r.shared_at > NOW() - INTERVAL '4 hours'
        """.trimIndent()).use { stmt ->
            stmt.setInt(1, request.stepId)
            stmt.setInt(2, EUserStatus.Enabled.value)
            stmt.executeQuery().use { rs ->
                var own = false
                var count = 0
                var reach: Int? = null
                var full: Int? = null
                val fuels = sortedSetOf<String>()
                while (rs.next()) {
                    if (rs.getInt(1) == member) {
                        own = true
                    } else {
                        count++
                        reach = minOf(reach ?: Int.MAX_VALUE, rs.getInt(2))
                        full = minOf(full ?: Int.MAX_VALUE, rs.getInt(3))
                        fuels.add(rs.getString(4))
                    }
                }
                GroupRange(own, count, reach, full, fuels.toList())
            }
        }
    }

    fun expire() = transaction(db) {
        (connection.connection as Connection).createStatement().use {
            it.executeUpdate("DELETE FROM fuel_range_shares WHERE shared_at <= NOW() - INTERVAL '4 hours'")
        }
    }
}
