package hollybike.api.services.rider

import hollybike.api.json
import hollybike.api.types.journey.*
import hollybike.api.types.user.EUserStatus
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import java.time.Year
import java.util.Base64
import kotlin.math.roundToInt

@Serializable
internal data class Motorcycle(
    val brand: String, val model: String, val year: Int, val cc: Int,
    val tankDl: Int, val consumptionDl: Int, val fuel: String,
) {
    fun validated(): Motorcycle {
        require(brand.isNotBlank() && brand.length <= 45 && model.isNotBlank() && model.length <= 65)
        require((brand + model).none { it.isISOControl() })
        require(year in 1885..(Year.now().value + 1) && cc in 1..10000)
        require(tankDl in 10..2000 && consumptionDl in 5..400)
        require(fuel in setOf("SP98", "E10", "SP95", "E85", "Gazole", "GPLc"))
        return copy(brand = brand.trim(), model = model.trim())
    }
}

@Serializable
internal data class GarageEdit(
    val action: String, val bike: Int? = null, val journey: Int? = null,
    val spec: Motorcycle? = null, val photo: String? = null,
) {
    // Omitted keeps the current picture. An empty string explicitly removes it.
    fun picture(): ByteArray? {
        if (photo.isNullOrEmpty()) return null
        require(photo.length <= 262144)
        return Base64.getDecoder().decode(photo).also {
            require(it.size in 4..196608 && it[0] == (-1).toByte() && it[1] == (-40).toByte() &&
                it[it.size - 2] == (-1).toByte() && it.last() == (-39).toByte())
        }
    }
}

@Serializable
internal data class Bike(val id: Int, val active: Boolean, val spec: Motorcycle, val photo: String?)

@Serializable
internal data class Recording(
    val id: Int, val event: Int?, val title: String?, val date: Long,
    val meters: Int?, val bike: Int?,
)

@Serializable
internal data class Logbook(val owner: Int, val bikes: List<Bike>, val records: List<Recording>, val companions: Int)

@Serializable
internal data class Outline(val id: Int, val lines: List<List<List<Double>>>)

internal class RiderDenied : RuntimeException()

// Keep separate legs, strip all per-fix metadata and bound the cost of each map overlay.
internal fun GeoJson.outline(id: Int): Outline {
    fun lines(shape: GeoJson?): List<List<GeoJsonCoordinates>> = when (shape) {
        is FeatureCollection -> shape.features.flatMap(::lines)
        is Feature -> lines(shape.geometry)
        is GeometryCollection -> shape.geometries.flatMap(::lines)
        is LineString -> listOf(shape.coordinates)
        is MultiLineString -> shape.coordinates
        else -> emptyList()
    }
    val tracks = lines(this).filter { path ->
        path.size >= 2 && path.all { it.size >= 2 && it[0] in -180.0..180.0 && it[1] in -90.0..90.0 }
    }.take(128)
    val total = tracks.sumOf { it.size }
    return Outline(id, tracks.map { path ->
        val count = minOf(path.size, maxOf(2, (1024.0 * path.size / total).roundToInt()))
        List(count) { i ->
            val point = path[(i.toLong() * (path.size - 1) / (count - 1)).toInt()]
            List(2) { (point[it] * 100000).roundToInt() / 100000.0 }
        }
    })
}

// Snapshot the chosen bike when recording is finalized, in the same transaction.
internal fun attachRiderBike(sql: Connection, user: Int, id: Int, shape: GeoJson, bike: Int? = null) {
    sql.prepareStatement("""
        UPDATE users_journeys SET rider_bike = (SELECT id FROM rider_bikes WHERE owner = ? AND
            CASE WHEN ?::int IS NULL THEN active ELSE id = ? END),
            rider_outline = ? WHERE id_user_journey = ? AND "user" = ?
    """).use {
        it.setInt(1, user)
        it.setObject(2, bike)
        it.setObject(3, bike)
        it.setString(4, Json.encodeToString(shape.outline(id)))
        it.setInt(5, id)
        it.setInt(6, user)
        check(it.executeUpdate() == 1)
    }
}

internal class RiderStore(private val db: Database) {
    internal fun <T> account(user: Int, lock: Boolean = false, block: Connection.() -> T): T = transaction(db) {
        val sql = connection.connection as Connection
        val suffix = if (lock) " FOR UPDATE" else ""
        sql.prepareStatement("SELECT id_user FROM users WHERE id_user = ? AND status = ?$suffix").use {
            it.setInt(1, user)
            it.setInt(2, EUserStatus.Enabled.value)
            it.executeQuery().use { rows -> if (!rows.next()) throw RiderDenied() }
        }
        sql.block()
    }

    fun read(user: Int, edit: GarageEdit? = null): Logbook = account(user, edit != null) {
        if (edit != null) change(user, edit)
        val bikes = prepareStatement("SELECT * FROM rider_bikes WHERE owner = ? ORDER BY active DESC, id").use {
            it.setInt(1, user)
            it.executeQuery().use { r ->
                buildList {
                    while (r.next()) {
                        val spec = Motorcycle(r.getString("brand"), r.getString("model"), r.getInt("model_year"),
                            r.getInt("engine_cc"), r.getInt("tank_dl"), r.getInt("consumption_dl"), r.getString("fuel"))
                        add(Bike(r.getInt("id"), r.getBoolean("active"), spec,
                            r.getBytes("photo")?.let { bytes -> Base64.getEncoder().encodeToString(bytes) }))
                    }
                }
            }
        }
        val records = prepareStatement("""
            SELECT id_user_journey, event, name, created_at, total_distance, rider_bike
            FROM users_journeys WHERE "user" = ? ORDER BY created_at DESC, id_user_journey DESC
        """).use {
            it.setInt(1, user)
            it.executeQuery().use { r ->
                buildList {
                    while (r.next()) {
                        add(Recording(r.getInt(1), r.getObject(2) as Int?, r.getString(3),
                            r.getTimestamp(4).time, (r.getObject(5) as Number?)?.toDouble()?.roundToInt(), r.getObject(6) as Int?))
                    }
                }
            }
        }
        // Count distinct riders with their own recording, not registrations or live positions.
        val companions = prepareStatement("""
            SELECT COUNT(DISTINCT j."user") FROM users_journeys j
            JOIN users u ON u.id_user = j."user"
            JOIN events e ON e.id_event = j.event AND e.association = u.association
            JOIN users me ON me.id_user = ? AND me.association = e.association
            WHERE j."user" <> me.id_user AND u.status = ? AND EXISTS (
                SELECT 1 FROM users_journeys m WHERE m."user" = me.id_user AND m.event = j.event
            )
        """).use {
            it.setInt(1, user)
            it.setInt(2, EUserStatus.Enabled.value)
            it.executeQuery().use { r -> r.next(); r.getInt(1) }
        }
        Logbook(user, bikes, records, companions)
    }

    private fun Connection.change(user: Int, edit: GarageEdit) {
        val owned = prepareStatement("SELECT id FROM rider_bikes WHERE owner = ?").use {
            it.setInt(1, user)
            it.executeQuery().use { r -> buildSet { while (r.next()) add(r.getInt(1)) } }
        }
        if (edit.bike != null && edit.bike !in owned) throw RiderDenied()
        when (edit.action) {
            "save" -> {
                val b = requireNotNull(edit.spec).validated()
                val create = edit.bike == null
                require(!create || owned.size < 12)
                val picture = edit.picture()
                val sql = if (create) """
                    INSERT INTO rider_bikes(brand,model,model_year,engine_cc,tank_dl,consumption_dl,fuel,photo,owner,active)
                    VALUES (?,?,?,?,?,?,?,?,?,?)
                """ else """
                    UPDATE rider_bikes SET brand=?, model=?, model_year=?, engine_cc=?, tank_dl=?, consumption_dl=?,
                        fuel=?, photo=CASE WHEN ? THEN ? ELSE photo END WHERE owner=? AND id=?
                """
                prepareStatement(sql).use {
                    it.setString(1, b.brand)
                    it.setString(2, b.model)
                    it.setInt(3, b.year)
                    it.setInt(4, b.cc)
                    it.setInt(5, b.tankDl)
                    it.setInt(6, b.consumptionDl)
                    it.setString(7, b.fuel)
                    if (create) {
                        it.setBytes(8, picture)
                        it.setInt(9, user)
                        it.setBoolean(10, owned.isEmpty())
                    } else {
                        it.setBoolean(8, edit.photo != null)
                        it.setBytes(9, picture)
                        it.setInt(10, user)
                        it.setInt(11, edit.bike)
                    }
                    check(it.executeUpdate() == 1)
                }
            }
            "select" -> {
                prepareStatement("UPDATE rider_bikes SET active=false WHERE owner=? AND active").use {
                    it.setInt(1, user)
                    it.executeUpdate()
                }
                if (edit.bike != null) prepareStatement("UPDATE rider_bikes SET active=true WHERE owner=? AND id=?").use {
                    it.setInt(1, user)
                    it.setInt(2, edit.bike)
                    check(it.executeUpdate() == 1)
                }
            }
            "delete" -> prepareStatement("DELETE FROM rider_bikes WHERE owner=? AND id=?").use {
                it.setInt(1, user)
                it.setInt(2, requireNotNull(edit.bike))
                check(it.executeUpdate() == 1)
            }
            "assign" -> prepareStatement("""UPDATE users_journeys SET rider_bike=? WHERE "user"=? AND id_user_journey=?""").use {
                it.setObject(1, edit.bike)
                it.setInt(2, user)
                it.setInt(3, requireNotNull(edit.journey))
                if (it.executeUpdate() != 1) throw RiderDenied()
            }
            else -> throw IllegalArgumentException()
        }
    }

    // Migrate old recordings lazily. Never hold a DB transaction open during storage I/O.
    suspend fun outlines(user: Int, ids: Set<Int>, fetch: suspend (String) -> ByteArray?): List<Outline> {
        require(ids.size in 1..16 && ids.all { it > 0 })
        val rows = account(user) {
            prepareStatement("""SELECT id_user_journey, journey, rider_outline FROM users_journeys
                WHERE "user"=? AND id_user_journey IN (${ids.joinToString { "?" }})""").use {
                it.setInt(1, user)
                ids.forEachIndexed { index, id -> it.setInt(index + 2, id) }
                it.executeQuery().use { r ->
                    buildList { while (r.next()) add(Triple(r.getInt(1), r.getString(2), r.getString(3))) }
                }
            }
        }
        if (rows.size != ids.size) throw RiderDenied()
        return rows.mapNotNull { (id, path, cached) ->
            if (cached != null) return@mapNotNull Json.decodeFromString<Outline>(cached)
            val shape = try {
                val bytes = fetch(path) ?: return@mapNotNull null
                json.decodeFromString<GeoJson>(bytes.decodeToString()).outline(id)
            } catch (e: CancellationException) {
                throw e
            } catch (_: Exception) {
                return@mapNotNull null
            }
            account(user) {
                prepareStatement("""UPDATE users_journeys SET rider_outline=? WHERE id_user_journey=? AND "user"=? AND journey=?""").use {
                    it.setString(1, Json.encodeToString(shape))
                    it.setInt(2, id)
                    it.setInt(3, user)
                    it.setString(4, path)
                    if (it.executeUpdate() == 1) shape else null
                }
            }
        }
    }
}
