package hollybike.api.services.voyage

import hollybike.api.services.group.rideSession
import hollybike.api.services.trip.TripConflict
import hollybike.api.services.trip.TripDay
import hollybike.api.services.trip.TripDenied
import hollybike.api.services.workshop.WorkshopRoom
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.journey.calculateDistance
import hollybike.api.types.event.participation.EEventRole
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.sql.Connection
import java.sql.Timestamp
import java.time.DateTimeException
import java.time.LocalDate

@Serializable
internal data class TemplateLeg(val kind: String, val minutes: Int, val duration: Int, val activity: String)

@Serializable
internal data class Outline(
    val number: Int, val steps: Int, val providers: List<String>, val services: List<TemplateLeg>, val checks: Int,
)

@Serializable
internal data class TravelTemplate(val days: List<Outline>)

private fun date(value: String) = try {
    LocalDate.parse(value)
} catch (_: DateTimeException) {
    throw IllegalArgumentException()
}

internal data class TerrainCheck(val day: Int, val step: Int, val kind: String, val activity: String, val point: List<Double>)

// Never select free text, media or attribution. A check for a restricted branch cannot
// be widened to a whole new group, even when the caller can manage that branch.
internal fun Connection.checksFor(a: VoyageAccess): List<TerrainCheck> {
    if (!a.manager || a.phase != EEventStatus.Finished) throw TripDenied()
    val restricted = a.ride.coordination.branches.map { it.step }.toSet()
    val publicSteps = a.routes.map { it.step }.filterNot { it in restricted }.toSet()
    val locations = a.days.flatMap { day ->
        val legs = a.services.filter { it.day == day.id }.mapNotNull { it.step }
        (day.steps + legs).distinct().map { it to day.id }
    }.groupBy({ it.first }, { it.second })
    if (publicSteps.isEmpty()) return emptyList()
    return prepareStatement("""
        SELECT step,kind,activity,lon,lat FROM workshop_notes
        WHERE event=? AND NOT resolved AND step IS NOT NULL AND lon IS NOT NULL AND lat IS NOT NULL
        ORDER BY id
    """).use {
        it.setInt(1, a.event)
        it.executeQuery().use { r -> buildList {
            while (r.next()) {
                val step = r.getInt(1)
                if (step !in publicSteps) continue
                val point = listOf(r.getDouble(4), r.getDouble(5))
                if (point[0] !in -180.0..180.0 || point[1] !in -90.0..90.0) continue
                // A long route may span multiple days. Assign its marker only once.
                val day = a.stages.filter { it.step == step }.minByOrNull { stage ->
                    stage.line.minOf { calculateDistance(listOf(it, point)) }
                }?.day ?: locations[step]?.firstOrNull() ?: continue
                add(TerrainCheck(day, step, r.getString(2), r.getString(3), point))
            }
        } }
    }
}

internal fun VoyageAccess.template(checks: List<TerrainCheck>): TravelTemplate {
    if (!manager || phase != EEventStatus.Finished) throw TripDenied()
    if (days.isEmpty()) throw TripConflict()
    val origin = date(days.first().date).toEpochDay()
    return TravelTemplate(days.map { d ->
        val midnight = date(d.date).toEpochDay() * 86400000L - d.offset * 60000L
        val providers = plan.lodgings.filter { it.day == d.id }.map { it.name } +
            plan.supplies.filter { it.day == d.id }.map { it.name }
        val legs = services.filter { it.day == d.id }.map { s ->
            TemplateLeg(s.kind, ((s.start - midnight) / 60000).toInt(), ((s.end - s.start) / 60000).toInt(), s.activity)
        }
        val routesToday = d.steps + services.filter { it.day == d.id }.mapNotNull { it.step } +
            stages.filter { it.day == d.id }.mapNotNull { it.step }
        val count = routesToday.distinct().count { id -> routes.any { it.step == id } }
        Outline((date(d.date).toEpochDay() - origin + 1).toInt(), count, providers.distinct(), legs,
            checks.count { it.day == d.id })
    })
}

private fun label(kind: String) = when (kind) {
    "ride" -> "Parcours"
    "meal" -> "Repas"
    "stay" -> "Nuit"
    "train" -> "Train"
    "ferry" -> "Traversée"
    "walk" -> "Marche"
    "luggage" -> "Transfert de bagages"
    else -> "Activité"
}

internal fun Connection.reuse(a: VoyageAccess, c: VoyageChange): Int {
    val checks = checksFor(a)
    val template = a.template(checks)
    val first = date(requireNotNull(c.date))
    require(first.year in 2000..2100)
    val shift = (first.toEpochDay() - date(a.days.first().date).toEpochDay()) * 86400000L
    val start = a.days.minOf { it.start } + shift
    val finish = maxOf(a.days.maxOf { it.finish }, a.services.maxOfOrNull { it.end } ?: 0L) + shift
    require(start > a.now && finish > start)
    val draft = prepareStatement("""
        INSERT INTO events(name,association,status,owner,start_date_time,end_date_time,activity)
        VALUES(?,?,?,?,?,?,?) RETURNING id_event
    """).use {
        it.setString(1, "Grand voyage · $first")
        it.setInt(2, a.club)
        it.setInt(3, EEventStatus.Pending.value)
        it.setInt(4, a.self)
        it.setTimestamp(5, Timestamp(start))
        it.setTimestamp(6, Timestamp(finish))
        it.setString(7, a.activity)
        it.executeQuery().use { r -> r.next(); r.getInt(1) }
    }
    prepareStatement("""INSERT INTO event_participations(event,"user",role) VALUES(?,?,?)""").use {
        it.setInt(1, draft)
        it.setInt(2, a.self)
        it.setInt(3, EEventRole.Organizer.value)
        it.executeUpdate()
    }
    val routes = a.routes.mapIndexed { i, step ->
        step.step to prepareStatement("""
            INSERT INTO event_journey_steps(event,journey,name,position,is_current,pause_minutes,activity)
            VALUES(?,?,?,?,?,?,?) RETURNING id_event_journey_step
        """).use {
            it.setInt(1, draft)
            it.setInt(2, step.route.id)
            it.setString(3, "Étape ${i + 1}")
            it.setInt(4, i + 1)
            it.setBoolean(5, i == 0)
            it.setString(6, step.pauses?.joinToString(","))
            it.setString(7, step.activity)
            it.executeQuery().use { r -> r.next(); r.getInt(1) }
        }
    }.toMap()
    if (checks.isNotEmpty()) prepareStatement("""
        INSERT INTO workshop_notes(event,step,kind,activity,source,posted,body,lon,lat,copied_for_review)
        VALUES(?,?,?,?,'club',?,'Vérifier sur place avant le départ.',?,?,TRUE)
    """).use { insert ->
        for (note in checks) {
            insert.setInt(1, draft)
            insert.setInt(2, routes.getValue(note.step))
            insert.setString(3, note.kind)
            insert.setString(4, note.activity)
            insert.setLong(5, a.now)
            insert.setDouble(6, note.point[0])
            insert.setDouble(7, note.point[1])
            insert.addBatch()
        }
        insert.executeBatch()
    }
    // Whitelist only relative schedule, public providers and route references.
    // No original title, passenger, note, document, reservation or cost is copied.
    val days = a.days.mapIndexed { i, d ->
        TripDay(first.plusDays(template.days[i].number - 1L).toString(), "Jour ${i + 1}", d.start + shift,
            d.finish + shift, d.offset, d.endOffset, steps = d.steps.mapNotNull { routes[it] }, id = i + 1)
    }
    prepareStatement("INSERT INTO event_trips(event,revision,days) VALUES(?,?,?)").use {
        it.setInt(1, draft)
        it.setInt(2, days.size)
        it.setString(3, Json.encodeToString(days))
        it.executeUpdate()
    }
    val ids = a.days.mapIndexed { i, d -> d.id to (i + 1) }.toMap()
    // A public split may be carried forward. Rebind it to the new route version
    // and discard the previous list of affected bookings.
    val split = a.stages.map { s ->
        s.copy(day = ids.getValue(s.day), step = routes.getValue(requireNotNull(s.step)), changes = emptyList())
    }
    val source = split.firstOrNull()?.let { stage ->
        WorkshopRoom(this, rideSession(draft, a.self, false), false).step(stage.step).base
    }
    var next = 1
    val plan = VoyagePlan(
        stages = split, source = source,
        services = a.services.map {
            Service(next++, ids.getValue(it.day), label(it.kind), it.kind, it.start + shift, it.end + shift,
                it.offset, it.endOffset, it.activity, it.meters, step = routes[it.step], pause = it.pause)
        },
        supplies = a.plan.supplies.map {
            Supply(next++, ids.getValue(it.day), it.activity, it.kind, it.name, it.meters, backup = it.backup)
        },
        lodgings = a.plan.lodgings.map { Lodge(next++, ids.getValue(it.day), it.name) },
        next = next,
    )
    writeVoyage(draft, 1, plan, fromTemplate = true)
    return draft
}
