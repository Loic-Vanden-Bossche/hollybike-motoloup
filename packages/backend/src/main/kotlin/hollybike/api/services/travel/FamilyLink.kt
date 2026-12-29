package hollybike.api.services.travel

import hollybike.api.services.trip.TripConflict
import hollybike.api.services.trip.TripDenied
import hollybike.api.services.voyage.VoyageAccess
import hollybike.api.services.voyage.voyageAccess
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.user.EUserStatus
import kotlinx.serialization.Serializable
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.security.MessageDigest
import java.sql.Connection
import java.sql.ResultSet
import java.util.UUID

@Serializable
internal data class FamilyChange(
    val action: String, val id: Int? = null, val day: Int? = null, val service: Int? = null,
    val eta: Long? = null, val expires: Long? = null, val lat: Double? = null, val lon: Double? = null,
)

@Serializable
internal data class FamilyLink(
    val id: Int, val day: Int, val service: Int?, val title: String, val eta: Long, val expires: Long,
    val updated: Long, val arrived: Long?, val lat: Double?, val lon: Double?, val offset: Int,
)

@Serializable
internal data class FamilyList(val links: List<FamilyLink>, val token: String? = null)

@Serializable
internal data class FamilyToken(val token: String)

// Only these fields may be returned to a recipient. No member, event or service ID, even indirectly.
@Serializable
internal data class Arrival(
    val title: String, val eta: Long, val expires: Long, val updated: Long, val arrived: Long?,
    val lat: Double?, val lon: Double?, val offset: Int,
)

private fun ResultSet.link() = FamilyLink(
    getInt("id"), getInt("day"), getObject("service") as Int?, getString("title"), getLong("eta"),
    getLong("expires"), getLong("updated"), getObject("arrived") as Long?, getObject("lat") as Double?,
    getObject("lon") as Double?, getInt("utc_offset")
)

private fun String.fingerprint() = MessageDigest.getInstance("SHA-256").digest(encodeToByteArray()).toHexString()

internal fun Connection.enrollment(event: Int, user: Int): Long =
    prepareStatement("""SELECT joined_date_time FROM event_participations WHERE event=? AND "user"=? AND is_joined""").use {
        it.setInt(1, event)
        it.setInt(2, user)
        it.executeQuery().use { r ->
            if (!r.next()) throw TripDenied()
            r.getTimestamp(1).time
        }
    }

internal class FamilyStore(private val db: Database, private val clock: () -> Long = System::currentTimeMillis) {
    fun publicView(token: String): Arrival? = transaction(db) {
        if (token.length != 36) return@transaction null
        val sql = connection.connection as Connection
        val row = sql.prepareStatement("""
            SELECT l.* FROM voyage_links l JOIN users u ON u.id_user=l.owner AND u.status=?
            JOIN events e ON e.id_event=l.event AND e.association=u.association AND e.status<>?
            WHERE l.fingerprint=? AND l.expires>?
        """).use {
            it.setInt(1, EUserStatus.Enabled.value)
            it.setInt(2, EEventStatus.Cancelled.value)
            it.setString(3, token.fingerprint())
            it.setLong(4, clock())
            it.executeQuery().use { r ->
                if (!r.next()) return@transaction null
                val event = r.getInt("event")
                val user = r.getInt("owner")
                val link = r.link()
                val trip = try {
                    if (sql.enrollment(event, user) != r.getLong("enrollment")) return@transaction null
                    sql.voyageAccess(event, user)
                } catch (_: TripDenied) { return@transaction null }
                if (!link.valid(trip) || link.expires <= clock()) return@transaction null
                link
            }
        }
        Arrival(row.title, row.eta, row.expires, row.updated, row.arrived, row.lat, row.lon, row.offset)
    }

    private fun FamilyLink.valid(trip: VoyageAccess) =
        trip.days.any { it.id == day } && (service == null || trip.services.any { it.id == service && it.day == day })

    fun account(event: Int, user: Int, change: FamilyChange? = null): FamilyList = transaction(db) {
        val sql = connection.connection as Connection
        val trip = sql.voyageAccess(event, user, change != null)
        val joined = sql.enrollment(event, user)
        val now = clock()
        fun current() = sql.prepareStatement("""
            SELECT * FROM voyage_links WHERE event=? AND owner=? AND enrollment=? AND expires>? ORDER BY id DESC
        """).use {
            it.setInt(1, event)
            it.setInt(2, user)
            it.setLong(3, joined)
            it.setLong(4, now)
            it.executeQuery().use { r -> buildList { while (r.next()) add(r.link()) } }.filter { it.valid(trip) }
        }
        if (change == null) return@transaction FamilyList(current())
        sql.prepareStatement("DELETE FROM voyage_links WHERE event=? AND owner=? AND (expires<=? OR enrollment<>?)").use {
            it.setInt(1, event)
            it.setInt(2, user)
            it.setLong(3, now)
            it.setLong(4, joined)
            it.executeUpdate()
        }
        var token: String? = null
        val active = current()
        val previous = active.find { it.id == change.id }
        require(change.lat == null && change.lon == null ||
            change.lat != null && change.lat in -90.0..90.0 && change.lon != null && change.lon in -180.0..180.0)
        when (change.action) {
            "create" -> {
                val day = requireNotNull(trip.days.find { it.id == change.day })
                val service = change.service?.let { id ->
                    requireNotNull(trip.services.find { it.id == id && it.day == day.id })
                }
                val eta = requireNotNull(change.eta)
                val expires = requireNotNull(change.expires)
                require(active.size < 32 && eta > now && expires > eta && expires <= now + 30L * 86400000)
                token = UUID.randomUUID().toString()
                sql.prepareStatement("""
                    INSERT INTO voyage_links(event,day,service,owner,enrollment,fingerprint,title,eta,expires,updated,lat,lon,utc_offset)
                    VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)
                """).use {
                    it.setInt(1, event)
                    it.setInt(2, day.id)
                    it.setObject(3, change.service)
                    it.setInt(4, user)
                    it.setLong(5, joined)
                    it.setString(6, token.fingerprint())
                    it.setString(7, service?.name ?: day.title)
                    it.setLong(8, eta)
                    it.setLong(9, expires)
                    it.setLong(10, now)
                    it.setObject(11, change.lat)
                    it.setObject(12, change.lon)
                    it.setInt(13, service?.endOffset ?: day.endOffset)
                    it.executeUpdate()
                }
            }
            "revoke" -> sql.prepareStatement("DELETE FROM voyage_links WHERE id=? AND owner=? AND event=?").use {
                it.setInt(1, requireNotNull(change.id))
                it.setInt(2, user)
                it.setInt(3, event)
                it.executeUpdate()
            }
            "update", "arrive" -> {
                if (previous == null || previous.arrived != null) throw TripConflict()
                val done = change.action == "arrive"
                val eta = if (done) previous.eta else requireNotNull(change.eta)
                require(done || eta > now && eta < previous.expires)
                sql.prepareStatement("UPDATE voyage_links SET eta=?,updated=?,arrived=?,lat=?,lon=? WHERE id=?").use {
                    it.setLong(1, eta)
                    it.setLong(2, now)
                    it.setObject(3, now.takeIf { done })
                    it.setObject(4, change.lat.takeUnless { done })
                    it.setObject(5, change.lon.takeUnless { done })
                    it.setInt(6, previous.id)
                    it.executeUpdate()
                }
            }
            else -> throw IllegalArgumentException()
        }
        FamilyList(current(), token)
    }
}
