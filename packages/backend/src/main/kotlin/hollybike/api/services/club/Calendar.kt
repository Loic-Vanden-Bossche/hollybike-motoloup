package hollybike.api.services.club

import kotlinx.serialization.Serializable
import java.security.MessageDigest
import java.sql.Connection
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.UUID

@Serializable internal data class CalendarChange(val action: String, val id: Int? = null)
@Serializable internal data class CalendarItem(val event: Int, val name: String, val start: Long, val end: Long?)
@Serializable internal data class Subscription(val id: Int, val created: Long)
@Serializable internal data class PersonalCalendar(
    val name: String, val preview: List<CalendarItem>, val subscriptions: List<Subscription>, val path: String?,
)

private const val title = "HollyBike · Mes inscriptions"
private fun digest(key: String) = MessageDigest.getInstance("SHA-256").digest(key.encodeToByteArray())

private fun Connection.upcoming(member: Int, club: Int, preview: Boolean) = rows("""
    SELECT e.id_event,e.name,e.start_date_time,e.end_date_time
    FROM events e JOIN event_participations p ON p.event=e.id_event
    WHERE p."user"=? AND p.is_joined AND e.association=? AND e.status IN (2,4,5)
      AND e.start_date_time > (NOW() AT TIME ZONE 'UTC') ${if (preview) "" else "- INTERVAL '30 days'"}
    ORDER BY e.start_date_time,e.id_event ${if (preview) "LIMIT 3" else ""}
""", member, club) { CalendarItem(getInt(1), getString(2), requireNotNull(ms(3)), ms(4)) }

internal fun ClubLife.calendar(change: CalendarChange?): PersonalCalendar {
    var path: String? = null
    if (change != null) db.exists("SELECT 1 FROM users WHERE id_user=? FOR UPDATE", member)
    when (change?.action) {
        null -> Unit
        "create" -> {
            current(db.rows("SELECT count(*) FROM member_calendars WHERE member=?", member) { getInt(1) }.single() < 12,
                "Révoquez un ancien abonnement avant de créer un nouveau lien.")
            val key = UUID.randomUUID().toString()
            db.write("INSERT INTO member_calendars(member,association,digest,created) VALUES(?,?,?,?)",
                member, club, digest(key), System.currentTimeMillis())
            path = "/api/calendars/$key.ics"
        }
        "revoke" -> allowed(db.write(
            "DELETE FROM member_calendars WHERE id=? AND member=? AND association=?", requireNotNull(change.id), member, club,
        ) == 1)
        else -> throw IllegalArgumentException()
    }
    val subscriptions = db.rows("SELECT id,created FROM member_calendars WHERE member=? AND association=? ORDER BY id DESC",
        member, club) { Subscription(getInt(1), getLong(2)) }
    return PersonalCalendar(title, db.upcoming(member, club, true), subscriptions, path)
}

private val utc = DateTimeFormatter.ofPattern("yyyyMMdd'T'HHmmss'Z'").withZone(ZoneOffset.UTC)
private fun date(time: Long) = utc.format(Instant.ofEpochMilli(time))

// RFC 5545 limits a content line to 75 octets. Never split a UTF-8 code point.
internal fun icalText(value: String): String = buildString {
    var length = 0
    val escaped = value.replace("\\", "\\\\").replace(",", "\\,").replace(";", "\\;")
        .replace("\r\n", "\n").replace("\r", "\n").replace("\n", "\\n")
    escaped.codePoints().forEachOrdered { point ->
        if (point < 32 || point == 127) return@forEachOrdered
        val bytes = Character.toString(point).encodeToByteArray().size
        if (length + bytes > 75) { append("\r\n "); length = 1 }
        appendCodePoint(point)
        length += bytes
    }
}

internal fun Connection.calendarFeed(key: String): String? {
    if (key.length != 36) return null
    val (id, member, club) = rows("""
        SELECT c.id,c.member,c.association FROM member_calendars c
        JOIN users u ON u.id_user=c.member AND u.association=c.association AND u.status=1
        JOIN associations a ON a.id_association=c.association AND a.status=1 WHERE c.digest=? FOR UPDATE OF c
    """, digest(key)) { Triple(getInt(1), getInt(2), getInt(3)) }.singleOrNull() ?: return null
    val now = System.currentTimeMillis()
    val cutoff = now - 30L * 86400000
    write("DELETE FROM calendar_entries WHERE subscription=? AND starts < ?", id, cutoff)
    val items = upcoming(member, club, false).associateBy { it.event }
    val previous = rows("SELECT event,name,starts,ends,cancelled FROM calendar_entries WHERE subscription=?", id) {
        CalendarItem(getInt(1), getString(2), getLong(3), getObject(4) as Long?) to getBoolean(5)
    }.toMap()
    for ((entry, cancelled) in previous) {
        if (entry.event !in items && !cancelled) write("""
            UPDATE calendar_entries SET cancelled=true,revision=revision+1,changed=? WHERE subscription=? AND event=?
        """, now, id, entry.event)
    }
    for (entry in items.values) if (previous[entry] != false) {
        write("""
            INSERT INTO calendar_entries(subscription,event,name,starts,ends,cancelled,revision,changed)
            VALUES(?,?,?,?,?,false,0,?) ON CONFLICT(subscription,event) DO UPDATE SET name=excluded.name,
                starts=excluded.starts,ends=excluded.ends,cancelled=false,revision=calendar_entries.revision+1,changed=excluded.changed
        """, id, entry.event, entry.name, entry.start, entry.end, now)
    }
    val entries = rows("SELECT * FROM calendar_entries WHERE subscription=? ORDER BY starts,event", id) {
        buildList {
            add("BEGIN:VEVENT")
            add("UID:ride-$id-${getInt("event")}@hollybike")
            add("SEQUENCE:${getInt("revision")}")
            add("DTSTAMP:${date(getLong("changed"))}")
            add("DTSTART:${date(getLong("starts"))}")
            (getObject("ends") as Long?)?.let { add("DTEND:${date(it)}") }
            add(icalText("SUMMARY:" + getString("name")))
            add(if (getBoolean("cancelled")) "STATUS:CANCELLED" else "STATUS:CONFIRMED")
            add("END:VEVENT")
        }
    }
    return (listOf("BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//HollyBike//Club//FR", "X-WR-CALNAME:$title") +
        entries.flatten() + "END:VCALENDAR").joinToString("\r\n", postfix = "\r\n")
}
