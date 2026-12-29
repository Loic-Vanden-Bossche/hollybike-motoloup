package hollybike.api.services.club

import hollybike.api.services.notifications.insertNotice
import hollybike.api.types.event.Difficulty
import hollybike.api.types.event.activities as validActivities
import hollybike.api.types.event.levels
import hollybike.api.types.websocket.ClubNotification
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.sql.Connection
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

@Serializable internal data class SelectChange(val action: String, val filter: RideFilter? = null)
@Serializable internal data class RideFilter(
    val activities: List<String> = emptyList(), val days: List<Int> = emptyList(),
    val from: Int? = null, val until: Int? = null, val minutes: Int? = null,
    val effort: String? = null, val technical: String? = null, val climb: Int? = null, val water: Int? = null,
) {
    fun validate() {
        require(activities.distinct() == activities && validActivities.containsAll(activities))
        require(days.distinct() == days && days.all { it in 1..7 })
        require(from == null || from in 0..1439)
        require(until == null || until in (from ?: 0)..1440)
        require(minutes == null || minutes in 1..10080)
        require(listOfNotNull(effort, technical).all { it in levels })
        require(listOfNotNull(climb, water).all { it in 0..1000000 })
    }
}
@Serializable internal data class Selection(
    val filter: RideFilter, val subscribed: Boolean, val rides: List<Suggestion>, val relax: String?,
)
@Serializable internal data class Suggestion(
    val event: Int, val name: String, val activity: String, val start: Long, val matched: Int,
    val total: Int, val unknown: List<String>, val available: Boolean,
)
private val paris = ZoneId.of("Europe/Paris")
private val dateFormat = DateTimeFormatter.ofPattern("dd/MM/yyyy 'à' HH'h'mm").withZone(paris)
internal data class Candidate(
    val event: Int, val name: String, val activity: String, val start: Long, val end: Long?,
    val steps: List<Difficulty>, val available: Boolean,
) {
    fun assess(filter: RideFilter): Pair<Suggestion, List<String>> {
        val time = Instant.ofEpochMilli(start).atZone(paris)
        val minute = time.hour * 60 + time.minute
        val unknown = mutableListOf<String>()
        val failed = mutableListOf<String>()
        var total = 0
        fun check(key: String, label: String, matches: Boolean?) {
            total++
            if (matches == null) unknown.add(label)
            else if (!matches) failed.add(key)
        }
        // A known hard stretch disqualifies a ride even when other stretches are undocumented.
        fun within(results: List<Boolean?>): Boolean? = when {
            false in results -> false
            results.isEmpty() || null in results -> null
            else -> true
        }
        with(filter) {
            if (activities.isNotEmpty()) check("activities", "", activity in activities)
            if (days.isNotEmpty()) check("days", "", time.dayOfWeek.value in days)
            from?.let { check("from", "", minute >= it) }
            until?.let { check("until", "", minute <= it) }
            minutes?.let { limit ->
                val duration = end?.let { it - start } ?: steps.takeIf { it.isNotEmpty() && it.all { s -> s.seconds != null } }
                    ?.sumOf { requireNotNull(it.seconds) * 1000L }
                check("minutes", "Durée inconnue", duration?.let { it <= limit * 60000L })
            }
            effort?.let { max -> check("effort", "Effort inconnu", within(steps.map { s ->
                s.effort?.let { levels.indexOf(it) <= levels.indexOf(max) }
            })) }
            technical?.let { max -> check("technical", "Technicité inconnue", within(steps.map { s ->
                s.technical?.let { levels.indexOf(it) <= levels.indexOf(max) }
            })) }
            climb?.let { max ->
                val sum = steps.sumOf { it.climbMeters?.toLong() ?: 0L }
                check("climb", "Dénivelé inconnu", when {
                    sum > max -> false
                    steps.isEmpty() || steps.any { it.climbMeters == null } -> null
                    else -> true
                })
            }
            water?.let { max -> check("water", "Ravitaillement inconnu",
                within(steps.map { s -> s.waterGapMeters?.let { it <= max } })) }
        }
        return Suggestion(event, name, activity, start, total - unknown.size - failed.size, total, unknown, available) to failed
    }
}

private fun Connection.candidates(club: Int) = rows("""
    SELECT e.id_event, e.name, e.activity, e.start_date_time, e.end_date_time,
        ARRAY(SELECT s.difficulty FROM event_journey_steps s WHERE s.event=e.id_event AND s.activity=e.activity),
        (e.people_limit IS NULL OR e.people_limit > p.people + w.people + COALESCE(x.registered+x.reserved,0))
        AND (e.bike_limit IS NULL OR e.bike_limit > p.bikes + w.bikes + COALESCE(x.registered+x.reserved,0))
    FROM events e LEFT JOIN event_external_places x ON x.event=e.id_event
    CROSS JOIN LATERAL (
        SELECT count(*) people, count(*) FILTER(WHERE m.pilot IS NULL) bikes
        FROM event_participations r LEFT JOIN event_ride_members m ON m.participation=r.id_participation
        WHERE r.event=e.id_event AND r.is_joined
    ) p CROSS JOIN LATERAL (
        SELECT count(*) people, count(*) FILTER(WHERE pilot IS NULL) bikes
        FROM event_waitlist WHERE event=e.id_event AND deadline > EXTRACT(EPOCH FROM NOW())*1000
    ) w
    WHERE e.association=? AND e.status=2 AND e.start_date_time > NOW() AT TIME ZONE 'UTC'
    ORDER BY e.start_date_time,e.id_event
""", club) {
    Candidate(getInt(1), getString(2), getString(3), requireNotNull(ms(4)), ms(5),
        (getArray(6).array as Array<*>).map { if (it == null) Difficulty() else Json.decodeFromString<Difficulty>(it as String) },
        getBoolean(7))
}

internal fun ClubLife.selection(change: SelectChange?): Selection {
    val requested = change?.filter?.also { it.validate() }
    when (change?.action) {
        null -> Unit
        "preview" -> requireNotNull(requested)
        "save" -> {
            require(requireNotNull(requested) != RideFilter())
            db.write("""
                INSERT INTO ride_selections(member,association,criteria) VALUES (?,?,?)
                ON CONFLICT(member) DO UPDATE SET criteria=excluded.criteria,association=excluded.association
            """, member, club, Json.encodeToString(requested))
        }
        "remove" -> db.write("DELETE FROM ride_selections WHERE member=?", member)
        else -> throw IllegalArgumentException()
    }
    val saved = db.rows("SELECT criteria FROM ride_selections WHERE member=? AND association=?", member, club) {
        Json.decodeFromString<RideFilter>(getString(1))
    }.singleOrNull()
    val filter = requested ?: saved ?: RideFilter()
    val results = db.candidates(club).map { it.assess(filter) }
    val matches = results.filter { it.second.isEmpty() }.map { it.first }.sortedBy { it.unknown.size }
    val relax = if (matches.isNotEmpty()) null else results.filter { it.second.isNotEmpty() }
        .minByOrNull { it.second.size }?.second?.first()
    return Selection(filter, saved == filter, matches, relax)
}

internal fun Connection.pollPublication(event: Int) {
    val recipients = rows("""
        SELECT s.member,e.name,e.start_date_time FROM ride_poll_alerts s
        JOIN ride_polls p ON p.id=s.poll AND p.selected=s.choice
        JOIN events e ON e.id_event=p.event AND e.association=p.association
        JOIN users u ON u.id_user=s.member AND u.association=e.association AND u.status=1
        WHERE e.id_event=? AND e.status=2 AND e.start_date_time > NOW() AT TIME ZONE 'UTC'
        FOR UPDATE OF s
    """, event) { Triple(getInt(1), getString(2), requireNotNull(ms(3))) }
    for ((member, title, start) in recipients) {
        val date = dateFormat.format(Instant.ofEpochMilli(start))
        insertNotice(member, ClubNotification(title, "Votre choix a été retenu. Départ le $date. Inscrivez-vous.", event, start, "registration"),
            "poll/$event")
    }
    write("DELETE FROM ride_poll_alerts WHERE poll IN (SELECT id FROM ride_polls WHERE event=?)", event)
}

// The existing reminder job runs once a minute. A durable per-person key also deduplicates replicas.
internal fun Connection.selectionAlerts() {
    val searches = rows("""
        SELECT s.association,s.member,s.criteria FROM ride_selections s JOIN users u ON u.id_user=s.member
        JOIN associations a ON a.id_association=u.association
        WHERE u.status=1 AND a.status=1 AND s.association=u.association ORDER BY s.member FOR SHARE OF s
    """) { Triple(getInt(1), getInt(2), Json.decodeFromString<RideFilter>(getString(3))) }
    for ((club, subscribers) in searches.groupBy { it.first }) {
        val events = candidates(club).filter { it.available }
        if (events.isEmpty()) continue
        val excluded = rows("""
            SELECT s.member,e.id_event FROM ride_selections s JOIN events e ON e.association=s.association
            WHERE s.association=? AND e.status=2 AND e.start_date_time > NOW() AT TIME ZONE 'UTC' AND (
                EXISTS(SELECT 1 FROM event_participations p WHERE p.event=e.id_event AND p."user"=s.member AND p.is_joined)
                OR EXISTS(SELECT 1 FROM event_waitlist w WHERE w.event=e.id_event AND w.member=s.member)
                OR EXISTS(SELECT 1 FROM club_section_members m WHERE m.section=e.section_id AND m.member=s.member AND NOT m.subscribed)
                OR EXISTS(SELECT 1 FROM notifications n WHERE n."user"=s.member AND n.reminder_key='selection/'||e.id_event)
            )
        """, club) { getInt(1) to getInt(2) }.toSet()
        for ((_, member, filter) in subscribers) for (event in events) {
            if ((member to event.event) in excluded) continue
            val (suggestion, failed) = event.assess(filter)
            if (failed.isNotEmpty() || suggestion.unknown.isNotEmpty()) continue
            val date = dateFormat.format(Instant.ofEpochMilli(event.start))
            insertNotice(member, ClubNotification(event.name, "Une balade correspond à votre alerte. Départ le $date.",
                event.event, event.start, "registration"), "selection/${event.event}")
        }
    }
}
