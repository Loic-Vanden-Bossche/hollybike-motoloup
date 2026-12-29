package hollybike.api.services.travel

import hollybike.api.services.trip.TripConflict
import hollybike.api.services.trip.TripDenied
import hollybike.api.services.voyage.voyageAccess
import kotlinx.serialization.Serializable
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import java.util.Base64

@Serializable
internal data class DocumentChange(
    val action: String, val id: Int? = null, val day: Int? = null, val shared: Boolean = false,
    val title: String = "", val kind: String = "", val format: String = "", val content: String = "",
    val updated: Long? = null,
)

@Serializable
internal data class Ticket(
    val id: Int, val day: Int, val mine: Boolean, val shared: Boolean, val title: String,
    val kind: String, val format: String, val updated: Long, val size: Int,
)

@Serializable
internal data class FolderDay(val id: Int, val date: String, val title: String)

@Serializable
internal data class Folder(
    val manager: Boolean, val days: List<FolderDay>, val items: List<Ticket>,
    val content: String? = null, val revision: Int,
)

private fun DocumentChange.bytes(): ByteArray {
    require(title.isNotBlank() && title.length <= 100 && title.none { it.isISOControl() })
    require(kind in setOf("ticket", "contact", "address", "fallback", "other"))
    val bytes = Base64.getDecoder().decode(content)
    require(bytes.size in 1..3145728)
    require(when (format) {
        "text" -> bytes.size <= 12000 && bytes.decodeToString(throwOnInvalidSequence = true).isNotBlank()
        "jpg" -> bytes.size > 3 && bytes[0] == (-1).toByte() && bytes[1] == (-40).toByte() && bytes[2] == (-1).toByte()
        "png" -> bytes.size > 8 && bytes.copyOf(8).contentEquals(byteArrayOf(-119,80,78,71,13,10,26,10))
        "pdf" -> bytes.size > 8 && bytes.decodeToString(0, 5) == "%PDF-"
        else -> false
    })
    return bytes
}

// The manifest contains no attachment data. Recheck the membership on every fetch,
// including previously seen IDs. A new enrollment cannot revive a previous account's folder.
internal class DocumentStore(private val db: Database) {
    fun folder(event: Int, user: Int, c: DocumentChange? = null): Folder = transaction(db) {
        val sql = connection.connection as Connection
        val edit = c != null && c.action != "fetch"
        val trip = sql.voyageAccess(event, user, edit)
        val enrollment = sql.enrollment(event, user)
        val days = trip.days.map { FolderDay(it.id, it.date, it.title) }
        val allowed = days.map { it.id }.toSet()
        fun list() = sql.prepareStatement("""
            SELECT d.id,d.day,d.owner,d.shared,d.title,d.kind,d.format,d.updated,octet_length(d.content),d.enrollment,p.joined_date_time
            FROM voyage_documents d
            JOIN event_participations p ON p.event=d.event AND p."user"=d.owner AND p.is_joined
            JOIN users u ON u.id_user=d.owner AND u.association=? AND u.status=?
            WHERE d.event=? AND (d.owner=? OR d.shared)
            ORDER BY d.day,d.shared,d.updated DESC
        """).use {
            it.setInt(1, trip.club)
            it.setInt(2, hollybike.api.types.user.EUserStatus.Enabled.value)
            it.setInt(3, event)
            it.setInt(4, user)
            it.executeQuery().use { r -> buildList {
                while (r.next()) if (r.getInt(2) in allowed && r.getLong(10) == r.getTimestamp(11).time) {
                    add(Ticket(r.getInt(1), r.getInt(2), r.getInt(3) == user, r.getBoolean(4),
                        r.getString(5), r.getString(6), r.getString(7), r.getLong(8), r.getInt(9)))
                }
            } }
        }
        val items = list()
        var payload: String? = null
        if (c != null) {
            val item = c.id?.let { id ->
                val found = items.find { it.id == id } ?: throw TripDenied()
                if (found.updated != c.updated) throw TripConflict()
                if (edit && !found.mine && !(found.shared && trip.manager && c.action == "remove")) throw TripDenied()
                found
            }
            when (c.action) {
                "fetch" -> sql.prepareStatement("SELECT content FROM voyage_documents WHERE id=? AND updated=?").use {
                    it.setInt(1, requireNotNull(item).id)
                    it.setLong(2, item.updated)
                    it.executeQuery().use { r ->
                        if (!r.next()) throw TripConflict()
                        payload = Base64.getEncoder().encodeToString(r.getBytes(1))
                    }
                }
                "remove" -> sql.prepareStatement("DELETE FROM voyage_documents WHERE id=? AND event=?").use {
                    it.setInt(1, requireNotNull(item).id)
                    it.setInt(2, event)
                    it.executeUpdate()
                }
                "put" -> {
                    if (c.shared && !trip.manager) throw TripDenied()
                    val day = requireNotNull(c.day)
                    require(day in allowed && (item == null || item.day == day && item.shared == c.shared))
                    val bytes = c.bytes()
                    val count = items.filter { it.mine && it.id != c.id }
                    require(count.size < 100 && count.sumOf { it.size.toLong() } + bytes.size <= 50L * 1024 * 1024)
                    val stamp = maxOf(System.currentTimeMillis(), (item?.updated ?: 0L) + 1)
                    val query = if (item == null) """
                        INSERT INTO voyage_documents(title,kind,format,content,updated,event,day,owner,enrollment,shared)
                        VALUES (?,?,?,?,?,?,?,?,?,?)
                    """ else """
                        UPDATE voyage_documents SET title=?,kind=?,format=?,content=?,updated=? WHERE id=?
                    """
                    sql.prepareStatement(query).use {
                        it.setString(1, c.title.trim())
                        it.setString(2, c.kind)
                        it.setString(3, c.format)
                        it.setBytes(4, bytes)
                        it.setLong(5, stamp)
                        if (item == null) {
                            it.setInt(6, event)
                            it.setInt(7, day)
                            it.setInt(8, user)
                            it.setLong(9, enrollment)
                            it.setBoolean(10, c.shared)
                        } else it.setInt(6, item.id)
                        it.executeUpdate()
                    }
                }
                else -> throw IllegalArgumentException()
            }
        }
        Folder(trip.manager, days, if (edit) list() else items, payload, trip.revision)
    }
}
