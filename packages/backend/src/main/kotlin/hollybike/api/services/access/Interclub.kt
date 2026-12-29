package hollybike.api.services.access

import hollybike.api.services.waitlist.WaitConflict
import hollybike.api.services.waitlist.WaitDenied
import java.sql.Connection
import java.sql.ResultSet

private fun ResultSet.quota() = Quota(
    getInt("id"), getInt("club"), getString("club_name"), getObject("step") as Int?,
    getString("route"), getString("referent"), getInt("places"), getInt("confirmed"), getBoolean("joined"),
)

private const val QUOTA_FIELDS = """
    q.id,q.club,a.name AS club_name,q.step,coalesce(s.name,j.name,'Sortie entière') AS route,
    q.referent,q.places,(SELECT count(*) FROM interclub_bookings b WHERE b.quota=q.id) AS confirmed
"""

private const val QUOTA_TABLES = """
    FROM interclub_quotas q JOIN associations a ON a.id_association=q.club
    LEFT JOIN event_journey_steps s ON s.id_event_journey_step=q.step
    LEFT JOIN journeys j ON j.id_journey=s.journey
"""

internal fun Connection.quotas(event: Int): List<Quota> = rows("""
    SELECT $QUOTA_FIELDS,false AS joined $QUOTA_TABLES
    WHERE q.event=? AND NOT q.archived ORDER BY a.name,s.position,q.id
""", event) { it.quota() }

internal fun Connection.changeQuota(ride: Outing, change: AccessChange) {
    if (!ride.accepting) throw WaitConflict("Les inscriptions sont closes.")
    val quotas = quotas(ride.event)
    if (change.action == "cancelQuota") {
        val existing = quotas.firstOrNull { it.id == change.quota } ?: throw WaitDenied()
        if (existing.confirmed > 0) throw WaitConflict("Ce club a déjà des participants inscrits.")
        write("DELETE FROM interclub_quotas WHERE id=?", existing.id)
        return
    }
    val referent = change.referent.field(80)
    val places = requireNotNull(change.places)
    require(places in 1..10000)
    val club = requireNotNull(change.club)
    if (club == ride.host || rows("""
        SELECT 1 FROM associations WHERE id_association=? AND status=1
    """, club) { true }.isEmpty()) throw WaitDenied()
    if (change.step != null && rows("""
        SELECT 1 FROM event_journey_steps WHERE event=? AND id_event_journey_step=? FOR SHARE
    """, ride.event, change.step) { true }.isEmpty()) throw WaitConflict("Le parcours n’est plus disponible.")
    val previous = quotas.find { it.club == club && it.step == change.step }
    if (previous != null && places < previous.confirmed) {
        throw WaitConflict("Ce club compte déjà ${previous.confirmed} inscription(s). Augmentez le quota.")
    }
    val added = places - (previous?.places ?: 0)
    if (added > (ride.registration.remaining() ?: Int.MAX_VALUE)) throw WaitConflict("Il manque des places sur la sortie.")
    if (previous == null) {
        write("""
            INSERT INTO interclub_quotas(event,club,step,referent,places) VALUES (?,?,?,?,?)
        """, ride.event, club, change.step, referent, places)
    } else {
        write("UPDATE interclub_quotas SET referent=?,places=? WHERE id=?", referent, places, previous.id)
    }
}

private data class Invitation(
    val club: String, val event: Int, val name: String, val activity: String, val start: Long, val end: Long,
    val program: String, val quota: Quota,
)

// Filter by the logged-in member's active club in SQL. No name, id or email
// of members of either club is returned alongside the totals.
internal fun Connection.meetings(user: Int, change: AccessChange?): List<Meeting> {
    if (change != null) book(user, change)
    val items = rows("""
        SELECT h.name AS host,q.event,e.name AS outing,e.activity,e.start_date_time,e.end_date_time,
            e.description,$QUOTA_FIELDS,
            EXISTS(SELECT 1 FROM interclub_bookings b WHERE b.quota=q.id AND b.member=u.id_user) AS joined
        $QUOTA_TABLES
        JOIN users u ON u.association=q.club AND u.id_user=? AND u.status=1
        JOIN events e ON e.id_event=q.event JOIN associations h ON h.id_association=e.association
        WHERE NOT q.archived AND h.status=1 AND a.status=1 AND e.status=2 AND e.association<>q.club
            AND coalesce(e.end_date_time,e.start_date_time+interval '4 hours')>now()
        ORDER BY e.start_date_time,e.id_event,s.position,q.id
    """, user) {
        val start = it.getTimestamp("start_date_time").time
        Invitation(it.getString("host"), it.getInt("event"), it.getString("outing"),
            it.getString("activity"), start, it.getTimestamp("end_date_time")?.time ?: start + 4 * 3600000L,
            it.getString("description").orEmpty(), it.quota())
    }
    return items.groupBy { it.event }.values.map { choices ->
        with(choices.first()) { Meeting(club, event, name, activity, start, end, program, choices.map { it.quota }) }
    }
}

private fun Connection.book(user: Int, change: AccessChange) {
    val quota = requireNotNull(change.quota)
    val event = rows("""
        SELECT q.event FROM interclub_quotas q JOIN users u ON u.association=q.club
        WHERE q.id=? AND u.id_user=? AND u.status=1 AND NOT q.archived
    """, quota, user) { it.getInt(1) }.singleOrNull() ?: throw WaitDenied()
    val ride = outing(event)
    val invited = rows("""
        SELECT q.places,(SELECT count(*) FROM interclub_bookings WHERE quota=q.id),lower(u.email)
        FROM interclub_quotas q JOIN users u ON u.association=q.club
        JOIN associations a ON a.id_association=q.club
        WHERE q.id=? AND q.event=? AND NOT q.archived AND q.club<>?
            AND u.id_user=? AND u.status=1 AND a.status=1
    """, quota, event, ride.host, user) { Triple(it.getInt(1), it.getInt(2), it.getString(3)) }
        .singleOrNull() ?: throw WaitDenied()
    if (!ride.scheduled) throw WaitConflict("Les inscriptions sont closes.")
    when (change.action) {
        "join" -> {
            if (invited.second >= invited.first) throw WaitConflict("Les places de ce parcours sont attribuées.")
            if (rows("""
                SELECT 1 FROM discovery_passes WHERE event=? AND email=? AND state='accepted'
            """, event, invited.third) { true }.isNotEmpty()) throw WaitConflict("Vous avez déjà un pass pour cette sortie.")
            // A re-published ride requires fresh consent from both parties.
            write("""
                DELETE FROM interclub_bookings b USING interclub_quotas q
                WHERE b.quota=q.id AND b.event=? AND b.member=? AND q.archived
            """, event, user)
            if (write("""
                INSERT INTO interclub_bookings(quota,event,member) VALUES (?,?,?) ON CONFLICT DO NOTHING
            """, quota, event, user) == 0) throw WaitConflict("Vous avez déjà une place sur cette sortie.")
        }
        "leave" -> if (write("""
            DELETE FROM interclub_bookings WHERE quota=? AND member=? AND event=?
        """, quota, user, event) == 0) throw WaitConflict("Cette inscription n’existe plus.")
        else -> throw IllegalArgumentException()
    }
}
