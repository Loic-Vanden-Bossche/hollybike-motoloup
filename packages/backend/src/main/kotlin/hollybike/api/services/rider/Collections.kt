package hollybike.api.services.rider

import hollybike.api.services.fuel.validPoint
import hollybike.api.types.user.EUserStatus
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import java.util.UUID

@Serializable
internal data class WishPlace(val name: String, val point: List<Double>, val kind: String) {
    fun valid() = name.validWishName() && point.validPoint() &&
        kind in setOf("pass", "greenway", "view", "village", "other")
}

private fun String.validWishName() = isNotBlank() && length <= 80 && none { it.isISOControl() }

@Serializable
internal data class CollectionChange(
    val action: String, val id: Int? = null, val revision: Int? = null,
    val name: String? = null, val places: List<WishPlace>? = null, val selection: List<Int>? = null,
)

@Serializable
internal data class WishList(
    val id: Int, val revision: Int, val name: String, val places: List<WishPlace>, val shared: Boolean,
)

@Serializable
internal data class WishBook(val collections: List<WishList>, val token: String?)

@Serializable
internal data class SharedPlaces(val places: List<WishPlace>)

@Serializable
internal data class SharedKey(val token: String)

private fun Connection.lists(user: Int) = prepareStatement("""
    SELECT id, revision, name, places, share_id IS NOT NULL FROM rider_collections WHERE owner=? ORDER BY id DESC
""").use {
    it.setInt(1, user)
    it.executeQuery().use { r -> buildList {
        while (r.next()) add(WishList(r.getInt(1), r.getInt(2), r.getString(3),
            Json.decodeFromString(r.getString(4)), r.getBoolean(5)))
    } }
}

// Public links refer to an explicit snapshot. Even a name change revokes a previous selection.
internal fun RiderStore.collections(user: Int, change: CollectionChange? = null) =
    account(user, lock = change != null) {
        val lists = lists(user)
        if (change == null) return@account WishBook(lists, null)
        var token: UUID? = null
        val list = change.id?.let { id ->
            val previous = lists.firstOrNull { it.id == id } ?: throw PersonalRideMissing()
            if (previous.revision != change.revision) throw PersonalRideConflict()
            previous
        }
        when (change.action) {
            "save" -> {
                val name = requireNotNull(change.name)
                val places = requireNotNull(change.places)
                require(name.validWishName() && places.size <= 80 && places.all { it.valid() })
                if (list == null) require(lists.size < 40 && change.revision == null)
                val sql = if (list == null) "INSERT INTO rider_collections(name,places,owner) VALUES(?,?,?)"
                    else """UPDATE rider_collections SET name=?, places=?, revision=revision+1, share_id=NULL, selection=NULL
                            WHERE owner=? AND id=?"""
                prepareStatement(sql).use {
                    it.setString(1, name.trim())
                    it.setString(2, Json.encodeToString(places))
                    it.setInt(3, user)
                    if (list != null) it.setInt(4, list.id)
                    it.executeUpdate()
                }
            }
            "delete" -> prepareStatement("DELETE FROM rider_collections WHERE owner=? AND id=?").use {
                it.setInt(1, user)
                it.setInt(2, requireNotNull(list).id)
                it.executeUpdate()
            }
            "share", "revoke" -> {
                requireNotNull(list)
                val snapshot = if (change.action == "share") {
                    val indices = requireNotNull(change.selection)
                    require(indices.size in 1..10 && indices.distinct() == indices && indices.all { it in list.places.indices })
                    token = UUID.randomUUID()
                    Json.encodeToString(SharedPlaces(indices.map { list.places[it] }))
                } else null
                prepareStatement("""UPDATE rider_collections SET share_id=?, selection=?, revision=revision+1
                    WHERE owner=? AND id=?""").use {
                    it.setObject(1, token)
                    it.setString(2, snapshot)
                    it.setInt(3, user)
                    it.setInt(4, list.id)
                    it.executeUpdate()
                }
            }
            else -> throw IllegalArgumentException()
        }
        WishBook(lists(user), token?.toString())
    }

internal fun Database.sharedWishes(key: String): SharedPlaces? {
    if (key.length != 36) return null
    val token = runCatching { UUID.fromString(key) }.getOrNull() ?: return null
    return transaction(this) {
        val sql = connection.connection as Connection
        sql.prepareStatement("""SELECT selection FROM rider_collections
            JOIN users ON owner=id_user WHERE share_id=? AND users.status=?""").use {
            it.setObject(1, token)
            it.setInt(2, EUserStatus.Enabled.value)
            it.executeQuery().use { r -> if (r.next()) Json.decodeFromString<SharedPlaces>(r.getString(1)) else null }
        }
    }
}
