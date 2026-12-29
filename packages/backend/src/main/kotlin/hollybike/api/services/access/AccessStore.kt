package hollybike.api.services.access

import hollybike.api.services.auth.AuthService
import hollybike.api.services.waitlist.Registration
import hollybike.api.services.waitlist.WaitConflict
import hollybike.api.services.waitlist.WaitDenied
import hollybike.api.types.event.EEventStatus
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import java.sql.ResultSet
import java.util.UUID

internal class PassGone : RuntimeException()

internal fun <T> Connection.rows(query: String, vararg args: Any?, read: (ResultSet) -> T): List<T> =
    prepareStatement(query).use { stmt ->
        args.forEachIndexed { index, arg -> stmt.setObject(index + 1, arg) }
        stmt.executeQuery().use { r -> buildList { while (r.next()) add(read(r)) } }
    }

internal fun Connection.write(query: String, vararg args: Any?): Int = prepareStatement(query).use { stmt ->
    args.forEachIndexed { index, arg -> stmt.setObject(index + 1, arg) }
    stmt.executeUpdate()
}

internal fun String?.field(limit: Int) = requireNotNull(this).trim().also {
    require(it.length in 1..limit && '\u0000' !in it)
}

// A subsequent publication is not consent to restore an old pass or partnership.
// Keep the post-ride feedback window open when the organizer simply ends the ride.
internal fun withdrawPublication(sql: Connection, event: Int) {
    val withdrawn = sql.rows("SELECT status FROM events WHERE id_event=?", event) { EEventStatus[it.getInt(1)] }
        .singleOrNull() in listOf(EEventStatus.Pending, EEventStatus.Cancelled)
    if (!withdrawn) return
    sql.write("UPDATE discovery_links SET link=NULL WHERE event=?", event)
    sql.write("""
        UPDATE discovery_passes SET state='revoked',digest=NULL
        WHERE event=? AND state IN ('pending','accepted')
    """, event)
    sql.write("UPDATE interclub_quotas SET archived=TRUE,step=NULL WHERE event=?", event)
}

internal fun hasClubInvitation(sql: Connection, event: Int, step: Int): Boolean =
    sql.rows("SELECT id FROM interclub_quotas WHERE event=? AND step=? AND NOT archived", event, step) { it.getInt(1) }.isNotEmpty()

internal data class Outing(
    val registration: Registration, val host: Int, val club: String, val activity: String,
    val end: Long, val program: String, val link: String?, val rules: String, val opened: Int,
) {
    val event get() = registration.event
    val phase get() = registration.phase
    val finished get() = phase == EEventStatus.Finished
    val scheduled get() = phase == EEventStatus.Scheduled
    val accepting get() = phase == EEventStatus.Pending || scheduled
    val feedbackUntil get() = end + 30L * 24 * 3600000
}

internal fun Connection.outing(event: Int): Outing {
    val ride = Registration.lock(this, event) ?: throw PassGone()
    return rows("""
        SELECT e.association,a.name,e.activity,e.end_date_time,e.description,l.link,l.rules,l.opened
        FROM events e JOIN associations a ON a.id_association=e.association
        LEFT JOIN discovery_links l ON l.event=e.id_event
        WHERE e.id_event=? AND a.status=1
    """, event) {
        Outing(ride, it.getInt(1), it.getString(2), it.getString(3),
            it.getTimestamp(4)?.time ?: ride.start + 4 * 3600000L, it.getString(5).orEmpty(),
            it.getString(6), it.getString(7).orEmpty(), it.getInt(8))
    }.singleOrNull() ?: throw PassGone()
}

internal class AccessStore(private val db: Database, private val auth: AuthService) {
    fun board(event: Int, user: Int, change: AccessChange?): AccessBoard = transaction(db) {
        val sql = connection.connection as Connection
        val ride = sql.outing(event)
        val admin = sql.rows("""
            SELECT u.scope >= 2 FROM users u WHERE u.id_user=? AND u.association=? AND u.status=1
                AND (u.scope >= 2 OR EXISTS (
                    SELECT 1 FROM event_participations p
                    WHERE p.event=? AND p."user"=u.id_user AND p.role=2 AND p.is_joined
                ))
        """, user, ride.host, event) { it.getBoolean(1) }.singleOrNull() ?: throw WaitDenied()
        if (change != null) {
            when (change.action) {
                "open" -> {
                    if (!ride.accepting) throw WaitConflict("Les demandes sont closes.")
                    sql.write("""
                        INSERT INTO discovery_links (event,link,rules) VALUES (?,?,?)
                        ON CONFLICT(event) DO UPDATE SET link=excluded.link,rules=excluded.rules
                    """, event, UUID.randomUUID(), change.rules.field(500))
                }
                "close" -> sql.write("UPDATE discovery_links SET link=NULL WHERE event=?", event)
                "invite", "cancelQuota" -> sql.changeQuota(ride, change)
                else -> sql.decide(ride, change, admin)
            }
        }
        // Reload under the same event lock, with fresh counts, including
        // places just released for the first person in the waiting list.
        val current = if (change == null) ride else sql.outing(event)
        val clubs = sql.rows("""
            SELECT id_association,name FROM associations WHERE status=1 AND id_association<>? ORDER BY name
        """, ride.host) { Choice(it.getInt(1), it.getString(2)) }
        val steps = sql.rows("""
            SELECT s.id_event_journey_step,coalesce(s.name,j.name) FROM event_journey_steps s
            JOIN journeys j ON j.id_journey=s.journey WHERE s.event=? ORDER BY s.position
        """, event) { Choice(it.getInt(1), it.getString(2)) }
        AccessBoard(current.link, current.rules, current.registration.remaining(), admin,
            sql.requests(event), steps, clubs, sql.quotas(event), sql.metrics(current))
    }

    fun visit(change: DiscoveryChange): Guest? = transaction(db) {
        (connection.connection as Connection).discovery(change)
    }

    fun link(pass: String, user: Int) = transaction(db) {
        val sql = connection.connection as Connection
        val (ride, guest) = sql.approved(pass)
        if (sql.rows("""
            SELECT 1 FROM users WHERE id_user=? AND association=? AND lower(email)=? AND status=1 FOR SHARE
        """, user, ride.host, guest.email) { it.getInt(1) }.isEmpty()) throw WaitDenied()
        sql.attach(ride, guest, user)
    }

    fun signup(request: PassSignup) = transaction(db) {
        val sql = connection.connection as Connection
        val (ride, guest) = sql.approved(request.pass)
        val (user, account) = auth.enrollGuest(guest.email, ride.host, request.username.field(60), request.password)
        sql.attach(ride, guest, user)
        account
    }

    fun meetings(user: Int, change: AccessChange?): List<Meeting> = transaction(db) {
        (connection.connection as Connection).meetings(user, change)
    }
}
