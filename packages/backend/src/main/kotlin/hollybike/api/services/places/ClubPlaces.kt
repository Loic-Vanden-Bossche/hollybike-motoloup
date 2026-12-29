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
internal data class PlaceInput(
    val name: String, val category: String, val point: List<Double>, val note: String = "",
    val address: String = "", val hours: String = ""
) {
    fun validate() {
        require(category in setOf("food", "parking", "view", "picnic", "stay", "workshop", "fuel", "road", "club", "water", "pump", "shelter", "charging"))
        require(category == "club" || (address.isEmpty() && hours.isEmpty()))
        require(listOf(address, hours).all { it.length <= 240 && it.none { ch -> ch.isISOControl() } })
        require(name.isNotBlank() && name.length <= 80 && name.none { it.isISOControl() })
        require(note.length <= 600 && '\u0000' !in note)
        require(point.size == 2 && point[0] in -180.0..180.0 && point[1] in -85.0..85.0)
    }
}

@Serializable
internal data class PlaceChange(
    val action: String, val id: Int? = null, val revision: Int? = null, val place: PlaceInput? = null,
    val comment: String = "", val photo: String? = null, val post: Int? = null, val previousPrimary: Int? = null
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
    val id: Int, val name: String, val category: String, val point: List<Double>, val verified: Long?,
    val address: String = "", val hours: String = "", val primary: Boolean = false, val cover: Int? = null
)

@Serializable
internal data class ClubLocations(val canManage: Boolean, val locations: List<ClubPlace>)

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

// Only return a post id. The photo endpoint checks the caller's current club on every read.
private const val cover = """(SELECT c.id FROM club_place_posts c
    WHERE c.place=p.id AND c.photo IS NOT NULL ORDER BY c.is_cover DESC, c.id LIMIT 1) AS cover"""

private fun ResultSet.pin() = ClubPlace(
    getInt("id"), getString("name"), getString("category"),
    listOf(getDouble("lon"), getDouble("lat")), getTimestamp("verified_at")?.time,
    getString("address"), getString("hours"), getBoolean("is_primary"), getInt("cover").takeIf { it > 0 }
)

private class Member(val db: Connection, val user: Int, val club: Int, val admin: Boolean) {
    fun manages(owner: Int) = admin || owner == user

    fun detail(id: Int): PlaceDetail {
        val detail = db.prepareStatement("""
            SELECT p.*, $cover, u.username AS creator, v.username AS checker FROM club_places p
            LEFT JOIN users u ON u.id_user=p.author AND u.association=p.association
            LEFT JOIN users v ON v.id_user=p.verifier AND v.association=p.association
            WHERE p.id=? AND p.association=?
        """).use {
            it.setInt(1, id)
            it.setInt(2, club)
            it.executeQuery().use { r ->
                if (!r.next()) throw PlaceMissing()
                PlaceDetail(r.pin(), r.getString("note"), r.getString("creator"), r.getString("checker"),
                    r.getInt("revision"), admin || (r.getString("category") != "club" && manages(r.getInt("author"))),
                    emptyList())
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

    private fun primary(): Int? = db.prepareStatement(
        "SELECT id FROM club_places WHERE association=? AND is_primary"
    ).use {
        it.setInt(1, club)
        it.executeQuery().use { r -> if (r.next()) r.getInt(1) else null }
    }

    private fun save(place: PlaceInput, id: Int?): Int {
        place.validate()
        val sql = if (id == null) """
            INSERT INTO club_places(name,category,lon,lat,note,address,hours,association,author,is_primary)
            VALUES(?,?,?,?,?,?,?,?,?,?) RETURNING id
        """ else """
            UPDATE club_places SET name=?,category=?,lon=?,lat=?,note=?,address=?,hours=?,revision=revision+1,
                verifier=NULL,verified_at=NULL WHERE association=? AND id=? RETURNING id
        """
        return db.prepareStatement(sql).use {
            it.setString(1, place.name.trim())
            it.setString(2, place.category)
            it.setDouble(3, place.point[0])
            it.setDouble(4, place.point[1])
            it.setString(5, place.note.trim())
            it.setString(6, place.address.trim())
            it.setString(7, place.hours.trim())
            it.setInt(8, club)
            it.setInt(9, id ?: user)
            if (id == null) it.setBoolean(10, place.category == "club" && primary() == null)
            it.executeQuery().use { row ->
                if (!row.next()) throw PlaceMissing()
                row.getInt(1)
            }
        }
    }

    private fun addPost(id: Int, edit: PlaceChange) {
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

    private fun promote(id: Int, previous: Int?) {
        val current = primary()
        if (current == id) return
        if (current != previous) throw PlaceConflict()
        db.prepareStatement("UPDATE club_places SET is_primary=false,revision=revision+1 WHERE association=? AND is_primary").use {
            it.setInt(1, club)
            it.executeUpdate()
        }
        db.prepareStatement("UPDATE club_places SET is_primary=true WHERE id=?").use {
            it.setInt(1, id)
            it.executeUpdate()
        }
    }

    fun change(edit: PlaceChange): PlaceDetail? {
        // Lock the parent first for changes to the main site, even when no sites exist yet.
        val changesPrimary = when (edit.action) {
            "create" -> edit.place?.category == "club"
            "primary", "delete" -> true
            else -> false
        }
        if (admin && changesPrimary) db.prepareStatement(
            "SELECT id_association FROM associations WHERE id_association=? FOR UPDATE"
        ).use {
            it.setInt(1, club)
            it.executeQuery().use { r -> if (!r.next()) throw PlaceMissing() }
        }
        if (edit.action == "create") {
            require(edit.id == null)
            val place = requireNotNull(edit.place)
            if (place.category == "club" && !admin) throw PlaceForbidden()
            val id = save(place, null)
            if (edit.photo != null) {
                require(place.category == "club")
                addPost(id, edit)
            }
            return detail(id)
        }
        val id = requireNotNull(edit.id)
        val official = db.prepareStatement(
            "SELECT author, revision, category FROM club_places WHERE id=? AND association=? FOR UPDATE"
        ).use {
            it.setInt(1, id)
            it.setInt(2, club)
            it.executeQuery().use { row ->
                if (!row.next()) throw PlaceMissing()
                val site = row.getString("category") == "club"
                if (site && !admin) throw PlaceForbidden()
                if (edit.action in setOf("update", "delete") && !manages(row.getInt("author"))) throw PlaceForbidden()
                if (edit.revision != row.getInt("revision")) throw PlaceConflict()
                site
            }
        }
        when (edit.action) {
            "update" -> {
                val place = requireNotNull(edit.place)
                require(official == (place.category == "club"))
                save(place, id)
            }
            "primary" -> {
                require(official)
                promote(id, edit.previousPrimary)
            }
            "cover" -> {
                require(official)
                db.prepareStatement("UPDATE club_place_posts SET is_cover=false WHERE place=? AND is_cover").use {
                    it.setInt(1, id)
                    it.executeUpdate()
                }
                db.prepareStatement("UPDATE club_place_posts SET is_cover=true WHERE place=? AND id=? AND photo IS NOT NULL").use {
                    it.setInt(1, id)
                    it.setInt(2, requireNotNull(edit.post))
                    if (it.executeUpdate() != 1) throw PlaceMissing()
                }
            }
            "delete" -> {
                if (official && primary() == id) db.prepareStatement(
                    "SELECT 1 FROM club_places WHERE association=? AND category='club' AND id<>? LIMIT 1"
                ).use {
                    it.setInt(1, club)
                    it.setInt(2, id)
                    it.executeQuery().use { r -> if (r.next()) throw PlaceConflict() }
                }
                db.prepareStatement("DELETE FROM club_places WHERE id=?").use {
                    it.setInt(1, id)
                    it.executeUpdate()
                }
                return null
            }
            "verify" -> db.prepareStatement("UPDATE club_places SET verifier=?,verified_at=now() WHERE id=?").use {
                require(!official)
                it.setInt(1, user)
                it.setInt(2, id)
                it.executeUpdate()
            }
            "post" -> {
                if (official) require(edit.photo != null)
                addPost(id, edit)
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
        if (official && edit.action != "update") db.prepareStatement(
            "UPDATE club_places SET revision=revision+1 WHERE id=?"
        ).use {
            it.setInt(1, id)
            it.executeUpdate()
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
            SELECT p.*, NULL::int AS cover FROM club_places p
            WHERE association=? AND category<>'club' AND id>? ORDER BY id LIMIT 200
        """).use {
            it.setInt(1, club)
            it.setInt(2, after)
            it.executeQuery().use { rows -> buildList { while (rows.next()) add(rows.pin()) } }
        }
    }

    fun locations(user: Int): ClubLocations = member(user) {
        db.prepareStatement("""
            SELECT p.*, $cover FROM club_places p WHERE association=? AND category='club'
            ORDER BY is_primary DESC, lower(name), id
        """).use {
            it.setInt(1, club)
            it.executeQuery().use { rows -> ClubLocations(admin, buildList { while (rows.next()) add(rows.pin()) }) }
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
