package hollybike.api.services.workshop

import hollybike.api.services.group.GroupConflict
import hollybike.api.services.group.GroupDenied
import hollybike.api.services.journey.RoadProfile
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.event.participation.EEventRole
import hollybike.api.types.journey.Feature
import hollybike.api.types.user.EUserStatus
import kotlinx.serialization.json.*
import java.sql.Timestamp
import java.time.Instant
import kotlin.math.roundToInt

internal fun Measurement.personal(track: WorkshopTrack?): Measurement {
    if (track == null) return this
    val times = ((track.source as? Feature)?.properties?.get("coordTimes") as? JsonArray)
    fun at(value: JsonElement?) = (value as? JsonPrimitive)?.contentOrNull?.let {
        runCatching { Instant.parse(it).toEpochMilli() }.getOrNull()
    }
    return copy(lines = track.preview(), start = at(times?.firstOrNull()), end = at(times?.lastOrNull()))
}

private data class Sample(val distance: Double?, val moving: Double?, val pause: Int?)

internal fun WorkshopRoom.report(): Pair<Report, Map<Int, String>> {
    organizer()
    if (phase != EEventStatus.Finished) throw GroupDenied()
    val samples = mutableMapOf<Int, MutableList<Sample>>()
    val own = mutableMapOf<Int, String>()
    // Only the organiser's own path is loaded. Other linked, active riders contribute
    // scalar measures, never names, positions, paths or media.
    sql.prepareStatement("""
        SELECT s.id_event_journey_step, j.total_distance, j.total_time, j.road_profile,
               CASE WHEN u.id_user=? THEN j.journey END
        FROM event_journey_steps s JOIN events e ON e.id_event=s.event
        JOIN event_participation_step_journeys l ON l.event_journey_step=s.id_event_journey_step
        JOIN event_participations p ON p.id_participation=l.event_participation AND p.event=e.id_event AND p.is_joined
        JOIN users u ON u.id_user=p."user" AND u.status=? AND u.association=e.association
        JOIN users_journeys j ON j.id_user_journey=l.journey AND j."user"=u.id_user AND j.event=e.id_event
            AND j.event_journey_step=s.id_event_journey_step
        WHERE s.event=?
    """).use {
        it.setInt(1, self)
        it.setInt(2, EUserStatus.Enabled.value)
        it.setInt(3, event)
        it.executeQuery().use { r ->
            while (r.next()) {
                val id = r.getInt(1)
                val road = r.getString(4)?.let { text -> Json.decodeFromString<RoadProfile>(text) }
                r.getString(5)?.let { path -> own[id] = path }
                val distance = (r.getObject(2) as? Number)?.toDouble()?.takeIf { it.isFinite() && it >= 0 }
                val moving = road?.moving?.toDouble() ?: (r.getObject(3) as? Number)?.toDouble()
                if (distance != null || moving != null) {
                    samples.getOrPut(id) { mutableListOf() }.add(Sample(distance, moving, road?.stopped))
                }
            }
        }
    }
    val (budget, spent) = sql.prepareStatement("""
        SELECT e.budget,COALESCE((SELECT SUM(x.amount) FROM expenses x WHERE x.event=e.id_event),0)
        FROM events e WHERE e.id_event=?
    """).use {
        it.setInt(1, event)
        it.executeQuery().use { r -> r.next(); (r.getObject(1) as Int?) to r.getLong(2) }
    }
    val measurements = steps.map { ref ->
        val data = samples[ref.step].orEmpty()
        fun mean(values: List<Number>, divisor: Int = 1): Int? =
            if (values.isEmpty()) null else (values.sumOf { it.toDouble() } / values.size / divisor).roundToInt()
        Measurement(ref.step, mean(data.mapNotNull { it.distance }), mean(data.mapNotNull { it.moving }, 60),
            mean(data.mapNotNull { it.pause }, 60), data.size, emptyList(), null, null)
    }
    return Report(measurements.count { it.count > 0 }, steps.size, budget, spent, measurements) to own
}

// Redistribute only across planned stops, never invent a stop or move a waypoint.
private fun adjustedPauses(planned: List<Int>?, actual: Int?): List<Int>? {
    if (planned == null || actual == null || planned.sum() == 0) return planned
    val total = planned.sum()
    return planned.map { (it * actual.toDouble() / total).roundToInt().coerceIn(0, 360) }
}

internal fun WorkshopRoom.nextEdition(c: WorkshopChange, templates: Map<String, List<Int>?>): Int {
    val result = report().first
    if (steps.isEmpty() || templates.keys != steps.map { it.base }.toSet()) throw GroupConflict()
    val start = requireNotNull(c.start)
    require(start in (now + 1)..(now + 10L * 366 * 86400000))
    val values = result.steps.associateBy { it.step }
    val pauses = steps.associate { ref ->
        val previous = templates[ref.base]
        ref.step to adjustedPauses(previous, values[ref.step]?.pause.takeIf { c.usePauses })
    }
    val measured = result.steps.takeIf { rows -> rows.all { it.minutes != null } }?.sumOf {
        it.minutes!!.toLong() + pauses[it.step].orEmpty().sum()
    }
    val duration = if (c.useDuration && measured != null && measured > 0) measured * 60000L
        else (ride.end - ride.group.start).coerceAtLeast(60000)
    val budget = if (c.useBudget) result.spent.takeIf { it in 0..Int.MAX_VALUE.toLong() }?.toInt()
        ?: throw GroupConflict() else result.budget
    val draft = sql.prepareStatement("""
        INSERT INTO events(name,association,status,owner,start_date_time,end_date_time,budget,activity)
        VALUES(?,?,?,?,?,?,?,?) RETURNING id_event
    """).use {
        it.setString(1, "${meta.first.take(200)} · Nouvelle édition")
        it.setInt(2, meta.second)
        it.setInt(3, EEventStatus.Pending.value)
        it.setInt(4, self)
        it.setTimestamp(5, Timestamp(start))
        it.setTimestamp(6, Timestamp(start + duration))
        it.setObject(7, budget)
        it.setString(8, meta.third)
        it.executeQuery().use { r -> r.next(); r.getInt(1) }
    }
    sql.prepareStatement("""
        INSERT INTO event_journey_steps(event,journey,name,position,is_current,pause_minutes,activity)
        VALUES(?,?,?,?,?,?,?)
    """).use { stmt ->
        steps.forEachIndexed { index, ref ->
            stmt.setInt(1, draft)
            stmt.setInt(2, ref.route.id)
            stmt.setString(3, ref.name.take(255))
            stmt.setInt(4, index + 1)
            stmt.setBoolean(5, index == 0)
            stmt.setString(6, pauses[ref.step]?.takeIf { it.isNotEmpty() }?.joinToString(","))
            stmt.setString(7, ref.activity)
            stmt.addBatch()
        }
        stmt.executeBatch()
    }
    sql.prepareStatement("""INSERT INTO event_participations(event,"user",role) VALUES(?,?,?)""").use {
        it.setInt(1, draft)
        it.setInt(2, self)
        it.setInt(3, EEventRole.Organizer.value)
        it.executeUpdate()
    }
    return draft
}
