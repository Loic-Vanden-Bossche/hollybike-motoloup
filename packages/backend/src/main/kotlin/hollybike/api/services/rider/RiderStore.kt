package hollybike.api.services.rider

import hollybike.api.json
import hollybike.api.types.journey.*
import hollybike.api.types.user.EUserStatus
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import java.time.Year
import java.util.Base64
import kotlin.math.roundToInt

@Serializable
internal data class Motorcycle(
    val brand: String, val model: String, val year: Int? = null, val cc: Int? = null,
    val tankDl: Int? = null, val consumptionDl: Int? = null, val fuel: String? = null,
) {
    fun validated(): Motorcycle {
        require(brand.isNotBlank() && brand.length <= 45 && model.isNotBlank() && model.length <= 65)
        require((brand + model).none { it.isISOControl() })
        require(year == null || year in 1885..(Year.now().value + 1))
        require(cc == null || cc in 1..10000)
        require(tankDl == null || tankDl in 10..2000)
        require(consumptionDl == null || consumptionDl in 5..400)
        require(fuel == null || fuel in setOf("SP98", "E10", "SP95", "E85", "Gazole", "GPLc"))
        return copy(brand = brand.trim(), model = model.trim())
    }
}

@Serializable
internal data class GarageEdit(
    val action: String, val bike: Int? = null, val journey: Int? = null,
    val spec: Motorcycle? = null, val photo: String? = null,
    val activity: String? = null, val cycle: JsonObject? = null,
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
internal data class Bike(
    val id: Int, val active: Boolean, val spec: Motorcycle, val photo: String?,
    val archived: Boolean = false, val services: Int? = null,
)

@Serializable
internal data class Recording(
    val id: Int, val event: Int?, val title: String?, val date: Long,
    val meters: Int?, val bike: Int?, val seconds: Long? = null,
    val ascent: Double? = null, val summit: Double? = null,
    val outing: String? = null, val step: String? = null, val destination: String? = null,
    val activity: String = "moto", val cycle: JsonObject? = null,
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
internal fun attachRiderBike(sql: Connection, user: Int, id: Int, shape: GeoJson, bike: Int? = null,
                             activity: String = "moto", cycle: JsonObject? = null) {
    validateActivity(activity, bike, cycle)
    sql.prepareStatement("""
        UPDATE users_journeys SET rider_bike = (SELECT id FROM rider_bikes WHERE owner = ? AND
            CASE WHEN ?::int IS NULL THEN active ELSE id = ? END),
            rider_outline = ?, activity = ?, rider_cycle = ? WHERE id_user_journey = ? AND "user" = ?
    """).use {
        it.setInt(1, user)
        it.setObject(2, bike)
        it.setObject(3, bike)
        it.setString(4, Json.encodeToString(shape.outline(id)))
        it.setString(5, activity)
        it.setString(6, cycle?.toString())
        it.setInt(7, id)
        it.setInt(8, user)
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

    fun read(user: Int, edit: GarageEdit? = null, legacy: Boolean = false): Logbook = account(user, edit != null) {
        if (edit != null) change(user, edit)
        // Old clients require every spec and cannot distinguish an archived bike.
        val bikes = prepareStatement("""
            SELECT *, (SELECT COUNT(*) FROM rider_maintenance m WHERE m.bike = rider_bikes.id) AS services
            FROM rider_bikes WHERE owner = ? AND
                (NOT ? OR (NOT archived AND model_year IS NOT NULL AND engine_cc IS NOT NULL
                    AND tank_dl IS NOT NULL AND consumption_dl IS NOT NULL AND fuel IS NOT NULL))
            ORDER BY archived, active DESC, id
        """).use {
            it.setBoolean(2, legacy)
            it.setInt(1, user)
            it.executeQuery().use { r ->
                buildList {
                    while (r.next()) {
                        val spec = Motorcycle(
                            r.getString("brand"), r.getString("model"),
                            r.getObject("model_year") as Int?, r.getObject("engine_cc") as Int?,
                            r.getObject("tank_dl") as Int?, r.getObject("consumption_dl") as Int?, r.getString("fuel")
                        )
                        add(Bike(r.getInt("id"), r.getBoolean("active"), spec,
                            r.getBytes("photo")?.let { bytes -> Base64.getEncoder().encodeToString(bytes) },
                            r.getBoolean("archived"), r.getInt("services")))
                    }
                }
            }
        }
        val records = prepareStatement("""
            SELECT j.id_user_journey, e.id_event, j.name, j.created_at, j.total_distance, j.rider_bike,
                   j.total_time, j.total_elevation_gain, j.max_elevation, e.name, s.name,
                   NULLIF(concat_ws(' ', p.place_name, p.city_name, p.county_name, p.country_name), ''), j.activity, j.rider_cycle
            FROM users_journeys j
            JOIN users u ON u.id_user = j."user"
            LEFT JOIN events e ON e.id_event = j.event AND e.association = u.association
            -- Older recordings had no step ID. Only infer a destination if
            -- there is exactly one possible route, never today's active step.
            LEFT JOIN event_journey_steps s ON s.event = e.id_event
                AND s.id_event_journey_step = COALESCE(j.event_journey_step, (
                    SELECT MIN(leg.id_event_journey_step)
                    FROM event_journey_steps leg WHERE leg.event = e.id_event
                    HAVING COUNT(*) = 1
                ))
            LEFT JOIN journeys route ON route.id_journey = s.journey
                                    AND route.association = u.association
            LEFT JOIN positions p ON p.id_position = COALESCE(route.destination, route."end")
            WHERE j."user" = ? ORDER BY j.created_at DESC, j.id_user_journey DESC
        """).use {
            it.setInt(1, user)
            it.executeQuery().use { r ->
                buildList {
                    while (r.next()) {
                        add(Recording(r.getInt(1), r.getObject(2) as Int?, r.getString(3),
                            r.getTimestamp(4).time, (r.getObject(5) as Number?)?.toDouble()?.roundToInt(), if (r.getString(13) == "moto") r.getObject(6) as Int? else 0,
                            r.getObject(7) as Long?, r.getObject(8) as Double?, r.getObject(9) as Double?,
                            r.getString(10), r.getString(11), r.getString(12), r.getString(13),
                            r.getString(14)?.let { cycle -> Json.decodeFromString<JsonObject>(cycle) }))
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
        val archived = prepareStatement("SELECT id, archived FROM rider_bikes WHERE owner = ?").use {
            it.setInt(1, user)
            it.executeQuery().use { r -> buildMap { while (r.next()) put(r.getInt(1), r.getBoolean(2)) } }
        }
        if (edit.bike != null && !(edit.action == "correct" && edit.bike == 0)) {
            val retired = archived[edit.bike] ?: throw RiderDenied()
            // Historical assignments, including undo, are independent of today's garage.
            if (retired) require(edit.action in setOf("restore", "archive", "assign", "correct"))
        }
        val available = archived.values.count { !it }
        when (edit.action) {
            "save" -> {
                val b = requireNotNull(edit.spec).validated()
                val create = edit.bike == null
                require(!create || available < 12)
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
                    it.setObject(3, b.year)
                    it.setObject(4, b.cc)
                    it.setObject(5, b.tankDl)
                    it.setObject(6, b.consumptionDl)
                    it.setString(7, b.fuel)
                    if (create) {
                        it.setBytes(8, picture)
                        it.setInt(9, user)
                        it.setBoolean(10, available == 0)
                    } else {
                        it.setBoolean(8, edit.photo != null)
                        it.setBytes(9, picture)
                        it.setInt(10, user)
                        it.setInt(11, edit.bike)
                    }
                    check(it.executeUpdate() == 1)
                }
            }
            "archive", "restore" -> {
                val id = requireNotNull(edit.bike)
                val archive = edit.action == "archive"
                if (archived[id] == archive) return
                require(archive || available < 12)
                // Never reselect on restore or replace an active bike without an explicit choice.
                prepareStatement("UPDATE rider_bikes SET archived=?, active=false WHERE owner=? AND id=?").use {
                    it.setBoolean(1, archive)
                    it.setInt(2, user)
                    it.setInt(3, id)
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
            "correct" -> {
                val activity = requireNotNull(edit.activity)
                val bike = edit.bike ?: 0
                validateActivity(activity, bike, edit.cycle)
                prepareStatement("""
                    UPDATE users_journeys SET rider_bike=?, activity=?, rider_cycle=?
                    WHERE "user"=? AND id_user_journey=?
                """).use {
                    it.setObject(1, bike.takeIf { id -> id > 0 })
                    it.setString(2, activity)
                    it.setString(3, edit.cycle?.toString())
                    it.setInt(4, user)
                    it.setInt(5, requireNotNull(edit.journey))
                    if (it.executeUpdate() != 1) throw RiderDenied()
                }
            }
            "assign" -> prepareStatement("""UPDATE users_journeys SET rider_bike=? WHERE "user"=? AND id_user_journey=? AND activity='moto'""").use {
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
