package hollybike.api.services.access

import hollybike.api.services.waitlist.WaitConflict
import hollybike.api.services.waitlist.WaitDenied
import hollybike.api.types.event.EEventStatus
import hollybike.api.utils.isValidMail
import java.security.MessageDigest
import java.sql.Connection
import java.sql.ResultSet
import java.util.UUID

private fun String?.token(): UUID {
    if (this?.length != 36) throw PassGone()
    return try { UUID.fromString(this) } catch (_: IllegalArgumentException) { throw PassGone() }
}

private fun UUID.digest(): ByteArray =
    MessageDigest.getInstance("SHA-256").digest(toString().toByteArray(Charsets.UTF_8))

private fun ResultSet.request() = DiscoveryRequest(
    getInt("id"), getString("name"), getString("email"), getString("state"),
    getBoolean("attended"), getString("feedback"), getBoolean("contact"), getString("membership"),
)

internal fun Connection.requests(event: Int): List<DiscoveryRequest> = rows("""
    SELECT id,name,email,state,attended,feedback,contact,membership
    FROM discovery_passes WHERE event=? ORDER BY id DESC
""", event) { it.request() }

// Measure return visits by attendance, never by a sign-up, a location or a
// photo. An unlinked discovery pass can count via another attended pass for
// the same club. An attached profile can also count via a later roll call.
internal fun Connection.metrics(ride: Outing): Metrics = rows("""
    SELECT count(*), count(*) FILTER (WHERE EXISTS (
        SELECT 1 FROM discovery_passes d JOIN events e ON d.event=e.id_event
        WHERE d.email=p.email AND d.attended AND e.association=? AND e.start_date_time>base.start_date_time
    ) OR EXISTS (
        SELECT 1 FROM event_participations ep JOIN events e ON ep.event=e.id_event
        JOIN ride_marks m ON m.participation=ep.id_participation
        WHERE ep."user"=p.member AND m.state='here' AND e.association=? AND e.start_date_time>base.start_date_time
    ))
    FROM discovery_passes p JOIN events base ON base.id_event=p.event WHERE p.event=? AND p.attended
""", ride.host, ride.host, ride.event) { Metrics(ride.opened, it.getInt(1), it.getInt(2)) }.single()

internal fun Connection.decide(ride: Outing, change: AccessChange, admin: Boolean) {
    val id = requireNotNull(change.request)
    val pass = rows("SELECT * FROM discovery_passes WHERE event=? AND id=?", ride.event, id) { it.request() }
        .singleOrNull() ?: throw WaitDenied()
    fun checkState(ok: Boolean) {
        if (!ok) throw WaitConflict("La demande a changé. Actualisez la liste.")
    }
    when (change.action) {
        "accept" -> {
            checkState(pass.state == "pending" && ride.scheduled)
            if (ride.registration.remaining() == 0) throw WaitConflict("Aucune place disponible.")
            if (alreadyBooked(ride.event, pass.email)) throw WaitConflict("Une place est déjà attribuée.")
            write("UPDATE discovery_passes SET state='accepted' WHERE id=?", id)
        }
        "refuse", "revoke" -> {
            val refuse = change.action == "refuse"
            checkState(pass.state == if (refuse) "pending" else "accepted")
            write("UPDATE discovery_passes SET state=?,digest=NULL WHERE id=?", if (refuse) "refused" else "revoked", id)
        }
        "attend" -> {
            checkState(pass.state == "accepted" && (ride.phase == EEventStatus.Now || ride.finished))
            write("UPDATE discovery_passes SET attended=true WHERE id=?", id)
        }
        "approveMembership", "denyMembership" -> {
            if (!admin) throw WaitDenied()
            checkState(pass.state == "accepted" && pass.attended && pass.membership == "requested" &&
                ride.finished && ride.registration.now < ride.feedbackUntil)
            write("UPDATE discovery_passes SET membership=? WHERE id=?",
                if (change.action == "approveMembership") "approved" else "refused", id)
        }
        else -> throw IllegalArgumentException()
    }
}

private fun Connection.alreadyBooked(event: Int, email: String) = rows("""
    SELECT 1 FROM users u WHERE lower(u.email)=? AND (
        EXISTS (SELECT 1 FROM event_participations p WHERE p.event=? AND p."user"=u.id_user AND p.is_joined)
        OR EXISTS (SELECT 1 FROM interclub_bookings b JOIN interclub_quotas q ON q.id=b.quota
                   WHERE b.event=? AND b.member=u.id_user AND NOT q.archived)
        OR EXISTS (SELECT 1 FROM event_waitlist w WHERE w.event=? AND w.member=u.id_user)
    )
""", email, event, event, event) { true }.isNotEmpty()

private data class Visit(val ride: Outing, val pass: DiscoveryRequest, val rules: String)

private fun Connection.visit(pass: String?): Visit {
    val digest = pass.token().digest()
    val event = rows("SELECT event FROM discovery_passes WHERE digest=?", digest) { it.getInt(1) }
        .singleOrNull() ?: throw PassGone()
    val ride = outing(event)
    // Re-read under the event lock: the host may have revoked this pass
    // between lookup and lock acquisition.
    val visit = rows("SELECT * FROM discovery_passes WHERE event=? AND digest=?", event, digest) {
        Visit(ride, it.request(), it.getString("rules"))
    }.singleOrNull() ?: throw PassGone()
    if (ride.phase in listOf(EEventStatus.Pending, EEventStatus.Cancelled) ||
        ride.registration.now >= ride.feedbackUntil ||
        !(visit.pass.state == "accepted" || (visit.pass.state == "pending" && ride.scheduled))) throw PassGone()
    return visit
}

private fun Connection.upcoming(ride: Outing): List<DiscoveryDate> = rows("""
    SELECT l.link,e.name,e.start_date_time,e.activity FROM events e JOIN discovery_links l ON l.event=e.id_event
    WHERE e.association=? AND e.status=2 AND e.start_date_time>now() AND l.link IS NOT NULL AND e.id_event<>?
    ORDER BY (e.activity=?) DESC,e.start_date_time,e.id_event LIMIT 5
""", ride.host, ride.event, ride.activity) {
    DiscoveryDate(it.getString(1), it.getString(2), it.getTimestamp(3).time, it.getString(4))
}

private fun Outing.guest(
    rules: String, state: String, pass: String? = null, membership: String = "none", feedback: String? = null,
    contact: Boolean = false, attended: Boolean = false, others: List<DiscoveryDate> = emptyList(),
) = Guest(club, event, registration.name, activity, registration.start,
    if (finished) minOf(end, registration.now) else end, rules, state, pass,
    program.takeIf { state == "accepted" && !finished }, membership, feedback, contact, attended, others)

private fun Connection.open(change: DiscoveryChange): Guest {
    val link = change.link.token()
    val event = rows("SELECT event FROM discovery_links WHERE link=?", link) { it.getInt(1) }
        .singleOrNull() ?: throw PassGone()
    val ride = outing(event)
    if (!ride.scheduled || ride.link != link.toString()) throw PassGone()
    if (change.action == "preview") {
        write("UPDATE discovery_links SET opened=opened+1 WHERE event=?", event)
        return ride.guest(ride.rules, "preview")
    }
    val name = change.name.field(60)
    val email = change.email.field(254).lowercase()
    require(email.isValidMail())
    val pass = UUID.randomUUID()
    if (write("""
        INSERT INTO discovery_passes(event,digest,name,email,rules) VALUES (?,?,?,?,?) ON CONFLICT DO NOTHING
    """, event, pass.digest(), name, email, ride.rules) != 1) {
        throw WaitConflict("Une demande existe déjà. Utilisez votre pass ou contactez le responsable.")
    }
    return ride.guest(ride.rules, "pending", pass.toString())
}

internal fun Connection.discovery(change: DiscoveryChange): Guest? {
    if (change.action == "preview" || change.action == "request") return open(change)
    val (ride, guest, rules) = visit(change.pass)
    var current = guest
    when (change.action) {
        "status" -> Unit
        "withdraw" -> {
            if (ride.finished) throw WaitConflict("La sortie est terminée.")
            write("UPDATE discovery_passes SET digest=NULL,state='revoked' WHERE id=?", guest.id)
            outing(ride.event).registration.reconcile()
            return null
        }
        "feedback", "membership" -> {
            if (!ride.finished || guest.state != "accepted") throw WaitConflict("Attendez la fin de la sortie.")
            if (change.action == "membership") {
                if (!guest.attended) throw WaitConflict("Le responsable doit d’abord confirmer votre présence.")
                if (guest.membership != "none") throw WaitConflict("La demande a déjà été traitée.")
                write("UPDATE discovery_passes SET membership='requested' WHERE id=?", guest.id)
                current = guest.copy(membership = "requested")
            } else {
                val feedback = change.feedback?.trim()?.takeIf { it.isNotBlank() }?.field(500)
                write("UPDATE discovery_passes SET feedback=?,contact=? WHERE id=?", feedback, change.contact, guest.id)
                current = guest.copy(feedback = feedback, contact = change.contact)
            }
        }
        else -> throw IllegalArgumentException()
    }
    return ride.guest(rules, current.state, membership = current.membership, feedback = current.feedback,
        contact = current.contact, attended = current.attended, others = if (ride.finished) upcoming(ride) else emptyList())
}

internal fun Connection.approved(pass: String): Pair<Outing, DiscoveryRequest> {
    val (ride, guest) = visit(pass)
    if (!ride.finished || !guest.attended || guest.state != "accepted" || guest.membership != "approved") throw WaitDenied()
    return ride to guest
}

internal fun Connection.attach(ride: Outing, guest: DiscoveryRequest, user: Int) {
    // The guest slot becomes one historical participation, with no restored
    // organizer role or media sharing. The old pass is burned atomically.
    write("""
        INSERT INTO event_participations("user",event,joined_date_time,is_images_public)
            SELECT ?,id_event,start_date_time,false FROM events WHERE id_event=?
        ON CONFLICT ("user",event) DO UPDATE SET
            is_joined=true,is_images_public=false,role=1,left_date_time=NULL,joined_date_time=excluded.joined_date_time
            WHERE NOT event_participations.is_joined
    """, user, ride.event)
    write("""
        UPDATE discovery_passes SET member=?,digest=NULL,state='linked',membership='linked' WHERE id=?
    """, user, guest.id)
}
