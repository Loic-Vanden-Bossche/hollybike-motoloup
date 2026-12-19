package hollybike.api.services.places

import hollybike.api.services.image.ImageMetadataService
import hollybike.api.types.user.EUserScope
import hollybike.api.types.user.EUserStatus
import kotlinx.serialization.Serializable
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import java.sql.ResultSet
import java.util.Base64

@Serializable
internal data class PlaceInput(val name: String, val category: String, val point: List<Double>, val note: String = "") {
    fun validate() {
        require(category in setOf("food", "parking", "view", "picnic", "stay", "workshop", "fuel", "road"))
        require(name.isNotBlank() && name.length <= 80 && name.none { it.isISOControl() })
        require(note.length <= 600 && '\u0000' !in note)
        require(point.size == 2 && point[0] in -180.0..180.0 && point[1] in -85.0..85.0)
    }
}

@Serializable
internal data class PlaceChange(
    val action: String, val id: Int? = null, val revision: Int? = null, val place: PlaceInput? = null,
    val comment: String = "", val photo: String? = null, val post: Int? = null
) {
    fun picture(): ByteArray? {
        val raw = photo ?: return null
        require(raw.length <= 262144)
        val data = Base64.getDecoder().decode(raw)
        require(data.size in 4..196608 && data[0] == (-1).toByte() && data[1] == (-40).toByte() &&
            data[data.size - 2] == (-1).toByte() && data.last() == (-39).toByte())
        val (w, h) = ImageMetadataService().getImageDimensions(data)
        require(w in 1..1600 && h in 1..1600)
        return data
    }
}

@Serializable
internal data class ClubPlace(
    val id: Int, val name: String, val category: String, val point: List<Double>, val verified: Long?
)

@Serializable
internal data class PlacePost(
    val id: Int, val author: String?, val created: Long, val comment: String, val photo: Boolean, val removable: Boolean
)

@Serializable
internal data class PlaceDetail(
    val item: ClubPlace, val note: String, val author: String?, val verifier: String?,
    val revision: Int, val editable: Boolean, val posts: List<PlacePost>
)

internal class PlaceMissing : RuntimeException()
internal class PlaceForbidden : RuntimeException()
internal class PlaceConflict : RuntimeException()

private fun ResultSet.pin() = ClubPlace(
    getInt("id"), getString("name"), getString("category"),
    listOf(getDouble("lon"), getDouble("lat")), getTimestamp("verified_at")?.time
)

private class Member(val db: Connection, val user: Int, val club: Int, val admin: Boolean) {
    fun manages(owner: Int) = admin || owner == user

    fun detail(id: Int): PlaceDetail {
        val detail = db.prepareStatement("""
            SELECT p.*, u.username AS creator, v.username AS checker FROM club_places p
            LEFT JOIN users u ON u.id_user=p.author AND u.association=p.association
            LEFT JOIN users v ON v.id_user=p.verifier AND v.association=p.association
            WHERE p.id=? AND p.association=?
        """).use {
            it.setInt(1, id)
            it.setInt(2, club)
            it.executeQuery().use { r ->
                if (!r.next()) throw PlaceMissing()
                PlaceDetail(r.pin(), r.getString("note"), r.getString("creator"), r.getString("checker"),
                    r.getInt("revision"), manages(r.getInt("author")), emptyList())
            }
        }
        // Never load image bytes when browsing places or reading the discussion.
        val posts = db.prepareStatement("""
            SELECT c.id, c.author, c.created, c.comment, c.photo IS NOT NULL AS picture, u.username
            FROM club_place_posts c LEFT JOIN users u ON u.id_user=c.author AND u.association=?
            WHERE c.place=? ORDER BY c.id DESC
        """).use {
            it.setInt(1, club)
            it.setInt(2, id)
            it.executeQuery().use { r -> buildList {
                while (r.next()) add(PlacePost(r.getInt("id"), r.getString("username"), r.getTimestamp("created").time,
                    r.getString("comment"), r.getBoolean("picture"), manages(r.getInt("author"))))
            } }
        }
        return detail.copy(posts = posts)
    }

    fun save(place: PlaceInput, id: Int?): Int {
        place.validate()
        val sql = if (id == null) """
            INSERT INTO club_places(name,category,lon,lat,note,association,author) VALUES(?,?,?,?,?,?,?) RETURNING id
        """ else """
            UPDATE club_places SET name=?,category=?,lon=?,lat=?,note=?,revision=revision+1,
                verifier=NULL,verified_at=NULL WHERE association=? AND id=? RETURNING id
        """
        return db.prepareStatement(sql).use {
            it.setString(1, place.name.trim())
            it.setString(2, place.category)
            it.setDouble(3, place.point[0])
            it.setDouble(4, place.point[1])
            it.setString(5, place.note.trim())
            it.setInt(6, club)
            it.setInt(7, id ?: user)
            it.executeQuery().use { row ->
                if (!row.next()) throw PlaceMissing()
                row.getInt(1)
            }
        }
    }

    fun change(edit: PlaceChange): PlaceDetail? {
        if (edit.action == "create") {
            require(edit.id == null)
            return detail(save(requireNotNull(edit.place), null))
        }
        val id = requireNotNull(edit.id)
        db.prepareStatement("SELECT author, revision FROM club_places WHERE id=? AND association=? FOR UPDATE").use {
            it.setInt(1, id)
            it.setInt(2, club)
            it.executeQuery().use { row ->
                if (!row.next()) throw PlaceMissing()
                if (edit.action in setOf("update", "delete") && !manages(row.getInt("author"))) throw PlaceForbidden()
                if (edit.revision != row.getInt("revision")) throw PlaceConflict()
            }
        }
        when (edit.action) {
            "update" -> save(requireNotNull(edit.place), id)
            "delete" -> {
                db.prepareStatement("DELETE FROM club_places WHERE id=?").use {
                    it.setInt(1, id)
                    it.executeUpdate()
                }
                return null
            }
            "verify" -> db.prepareStatement("UPDATE club_places SET verifier=?,verified_at=now() WHERE id=?").use {
                it.setInt(1, user)
                it.setInt(2, id)
                it.executeUpdate()
            }
            "post" -> {
                val photo = edit.picture()
                val comment = edit.comment.trim()
                require(comment.length <= 600 && '\u0000' !in comment && (comment.isNotEmpty() || photo != null))
                db.prepareStatement("INSERT INTO club_place_posts(place,author,comment,photo) VALUES(?,?,?,?)").use {
                    it.setInt(1, id)
                    it.setInt(2, user)
                    it.setString(3, comment)
                    it.setBytes(4, photo)
                    it.executeUpdate()
                }
            }
            "removePost" -> db.prepareStatement("""
                DELETE FROM club_place_posts WHERE place=? AND id=? AND (author=? OR ?)
            """).use {
                it.setInt(1, id)
                it.setInt(2, requireNotNull(edit.post))
                it.setInt(3, user)
                it.setBoolean(4, admin)
                if (it.executeUpdate() != 1) throw PlaceForbidden()
            }
            else -> throw IllegalArgumentException()
        }
        return detail(id)
    }
}

internal class ClubPlaces(private val db: Database) {
    // Resolve the current club on the server, including for administrators.
    private fun <T> member(user: Int, block: Member.() -> T) = transaction(db) {
        val sql = connection.connection as Connection
        val caller = sql.prepareStatement("SELECT association,scope FROM users WHERE id_user=? AND status=?").use {
            it.setInt(1, user)
            it.setInt(2, EUserStatus.Enabled.value)
            it.executeQuery().use { row ->
                if (!row.next()) throw PlaceForbidden()
                Member(sql, user, row.getInt(1), row.getInt(2) >= EUserScope.Admin.value)
            }
        }
        caller.block()
    }

    fun list(user: Int, after: Int): List<ClubPlace> = member(user) {
        db.prepareStatement("""
            SELECT id,name,category,lon,lat,verified_at FROM club_places
            WHERE association=? AND id>? ORDER BY id LIMIT 200
        """).use {
            it.setInt(1, club)
            it.setInt(2, after)
            it.executeQuery().use { rows -> buildList { while (rows.next()) add(rows.pin()) } }
        }
    }

    fun read(user: Int, id: Int) = member(user) { detail(id) }
    fun write(user: Int, change: PlaceChange) = member(user) { change(change) }

    fun photo(user: Int, place: Int, post: Int): ByteArray = member(user) {
        db.prepareStatement("""
            SELECT c.photo FROM club_place_posts c JOIN club_places p ON p.id=c.place
            WHERE c.id=? AND p.id=? AND p.association=? AND c.photo IS NOT NULL
        """).use {
            it.setInt(1, post)
            it.setInt(2, place)
            it.setInt(3, club)
            it.executeQuery().use { r ->
                if (!r.next()) throw PlaceMissing()
                r.getBytes(1)
            }
        }
    }
}
