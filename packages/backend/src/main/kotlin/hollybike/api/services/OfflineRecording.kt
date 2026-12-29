package hollybike.api.services

import hollybike.api.types.association.EAssociationsStatus
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.user.EUserStatus
import hollybike.api.utils.PositionSample
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject
import hollybike.api.services.rider.validateActivity
import java.sql.Connection
import kotlin.time.Clock

internal class RecordingDenied : RuntimeException()
internal class RecordingConflict : RuntimeException()
internal class AlreadyImported(val journey: Int) : RuntimeException()

// Shared by the club importer and the private journal, including older mobile clients.
// Epoch ms, longitude/latitude E5, altitude and accuracy in decimetres, speed in cm/s.
internal fun validateFixes(
    points: List<List<Long>>, now: Long = Clock.System.now().toEpochMilliseconds(), allowAcceleration: Boolean = false,
) {
    require(points.size in 2..JOURNAL_POINTS)
    var previous = 0L
    for (p in points) {
        // Only private recordings may include the linear acceleration magnitude in cm/s².
        require(p.size == 6 || (allowAcceleration && p.size == 7 && p[6] in 0..3500))
        require(p[0] in (previous + 1)..(now + 300000))
        require(p[1] in -18000000..18000000 && p[2] in -8500000..8500000)
        require(p[3] in -10000..120000 && p[4] in 0..1500 && p[5] in -1..15000)
        previous = p[0]
    }
}

@Serializable
internal data class OfflineRecording(
    val owner: Int, val event: Int, val step: Int?, val points: List<List<Long>>,
    // Old journals have no bike. Zero explicitly means no bike at departure.
    val bike: Int? = null, val shared: Boolean = false,
    val activity: String? = null, val cycle: JsonObject? = null,
    val route: Int? = null, val breaks: List<Int> = emptyList(),
) {
    fun samples(now: Long = Clock.System.now().toEpochMilliseconds()): List<PositionSample> {
        validateActivity(activity ?: "moto", bike, cycle)
        require(owner > 0 && event > 0 && (step == null || step > 0))
        validateFixes(points, now)
        require(route == null || route > 0)
        var last = 0
        for (index in breaks) {
            require(index in (last + 1) until points.size)
            last = index
        }
        return points.map { p ->
            PositionSample(p[0], p[2] / 1e5, p[1] / 1e5, p[3] / 10.0, p[4] / 10.0,
                p[5].takeIf { it >= 0 }?.div(100.0), null, null, null)
        }
    }

    // Check once before file I/O and again under lock in the final transaction.
    // The recorded step, not the current step at upload time, owns this journey.
    fun checkTarget(sql: Connection, digest: String) {
        sql.prepareStatement("""
            SELECT p.id_participation FROM event_participations p
            JOIN users u ON u.id_user=p."user"
            JOIN events e ON p.event=e.id_event AND u.association=e.association
            JOIN associations a ON a.id_association=e.association
            WHERE p."user"=? AND p.event=? AND p.is_joined AND u.status=? AND a.status=?
              AND e.status IN (?,?,?) FOR UPDATE OF p
        """).use {
            it.setInt(1, owner)
            it.setInt(2, event)
            it.setInt(3, EUserStatus.Enabled.value)
            it.setInt(4, EAssociationsStatus.Enabled.value)
            it.setInt(5, EEventStatus.Scheduled.value)
            it.setInt(6, EEventStatus.Now.value)
            it.setInt(7, EEventStatus.Finished.value)
            it.executeQuery().use { r -> if (!r.next()) throw RecordingDenied() }
        }
        sql.prepareStatement("""SELECT id_user_journey FROM users_journeys WHERE "user"=? AND offline_digest=?""").use {
            it.setInt(1, owner)
            it.setString(2, digest)
            it.executeQuery().use { r -> if (r.next()) throw AlreadyImported(r.getInt(1)) }
        }
        sql.prepareStatement("""
            SELECT EXISTS (SELECT 1 FROM event_journey_steps WHERE event=? AND id_event_journey_step=? AND journey=COALESCE(?,journey)),
                   EXISTS (SELECT 1 FROM event_journey_steps WHERE event=?),
                   EXISTS (SELECT 1 FROM users_journeys WHERE "user"=? AND event=?
                           AND event_journey_step IS NOT DISTINCT FROM ?),
                   EXISTS (SELECT 1 FROM users_events_positions WHERE "user"=? AND event=?
                           AND journey_step IS NOT DISTINCT FROM ?)
        """).use {
            it.setInt(1, event)
            it.setObject(2, step)
            it.setObject(3, route)
            it.setInt(4, event)
            for (i in listOf(5, 8)) {
                it.setInt(i, owner)
                it.setInt(i + 1, event)
                it.setObject(i + 2, step)
            }
            it.executeQuery().use { r ->
                r.next()
                if (if (step == null) r.getBoolean(2) else !r.getBoolean(1)) throw RecordingConflict()
                if (r.getBoolean(3) || (!shared && r.getBoolean(4))) throw RecordingConflict()
            }
        }
    }
}

// Single, isolated fixes do not describe a line. Keep them out of the
// computed track rather than joining them to a distant point.
internal fun recordingSections(raw: List<PositionSample>, cuts: Set<Long>): List<List<PositionSample>> = buildList {
    var from = 0
    for (i in 1 until raw.size) {
        val a = raw[i - 1]
        val b = raw[i]
        val dt = b.timeMillis - a.timeMillis
        val x = Math.IEEEremainder(b.lon - a.lon, 360.0) * 111195 * Math.cos(Math.toRadians((a.lat + b.lat) / 2))
        val y = (b.lat - a.lat) * 111195
        val jump = Math.hypot(x, y) > maxOf(100.0, dt * .1)
        if (b.timeMillis in cuts || dt > 120000 || jump) {
            if (i - from >= 2) add(raw.subList(from, i))
            from = i
        }
    }
    if (raw.size - from >= 2) add(raw.subList(from, raw.size))
}
