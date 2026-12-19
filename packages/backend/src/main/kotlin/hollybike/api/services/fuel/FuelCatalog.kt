package hollybike.api.services.fuel

import hollybike.api.json
import kotlinx.serialization.Serializable
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import java.time.LocalDateTime
import java.time.ZoneId
import java.util.zip.ZipInputStream
import javax.xml.stream.XMLInputFactory
import javax.xml.stream.XMLStreamConstants

@Serializable
data class FuelPrice(val price: Double, val updated: Long)

@Serializable
data class FuelStation(
    val id: Long, val point: List<Double>, val ville: String, val adresse: String,
    val highway: Boolean, val card: Boolean, val fuels: Map<String, FuelPrice>,
    val brand: String? = null,
)

@Serializable
data class FuelCatalog(
    val fetchedAt: Long,
    val stations: List<FuelStation>,
    val brandsImportedAt: Long? = null,
)

internal fun List<Double>.validPoint() =
    size == 2 && this[0] in -180.0..180.0 && this[1] in -85.0..85.0

/** Stream the DGCCRF archive. The source coordinates are in hundred-thousandths
 * of a degree and the timestamps are in French local time. */
internal fun readStations(bytes: ByteArray): List<FuelStation> {
    val factory = XMLInputFactory.newDefaultFactory().apply {
        setProperty(XMLInputFactory.SUPPORT_DTD, false)
        setProperty(XMLInputFactory.IS_SUPPORTING_EXTERNAL_ENTITIES, false)
    }
    val zone = ZoneId.of("Europe/Paris")
    val stations = mutableListOf<FuelStation>()
    ZipInputStream(bytes.inputStream()).use { zip ->
        require(zip.nextEntry != null)
        val xml = factory.createXMLStreamReader(zip)
        fun attr(key: String) = xml.getAttributeValue(null, key).orEmpty()
        var id = 0L
        var point = emptyList<Double>()
        var city = ""
        var address = ""
        var road = false
        var card = false
        val prices = mutableMapOf<String, FuelPrice>()
        val unavailable = mutableSetOf<String>()
        while (xml.hasNext()) {
            when (xml.next()) {
                XMLStreamConstants.START_ELEMENT -> when (xml.localName) {
                    "pdv" -> {
                        id = attr("id").toLong()
                        point = listOf("longitude", "latitude").map {
                            (attr(it).toDoubleOrNull() ?: Double.NaN) / 100000
                        }
                        city = ""
                        address = ""
                        road = attr("pop") == "A"
                        card = false
                        prices.clear()
                        unavailable.clear()
                    }
                    "ville" -> city = xml.elementText.trim()
                    "adresse" -> address = xml.elementText.trim()
                    "horaires" -> card = attr("automate-24-24") == "1"
                    "service" -> if (xml.elementText.trim() == "Automate CB 24/24") card = true
                    "rupture" -> if (attr("fin").isBlank()) unavailable += attr("nom")
                    "prix" -> {
                        val price = attr("valeur").toDoubleOrNull() ?: continue
                        val time = runCatching {
                            LocalDateTime.parse(attr("maj").replace(' ', 'T')).atZone(zone).toInstant().toEpochMilli()
                        }.getOrNull() ?: continue
                        if (price > 0 && price.isFinite()) prices[attr("nom")] = FuelPrice(price, time)
                    }
                }
                XMLStreamConstants.END_ELEMENT -> if (xml.localName == "pdv" && point.validPoint() &&
                    point.any { it != 0.0 } && city.isNotBlank()) {
                    val available = prices - unavailable
                    if (available.isNotEmpty()) stations += FuelStation(id, point, city, address, road, card, available)
                }
            }
        }
        xml.close()
    }
    return stations
}

internal class FuelStore(private val db: Database) {
    private fun <T> query(block: Connection.() -> T) = transaction(db) {
        (connection.connection as Connection).block()
    }

    private fun Connection.timestamp(lock: Boolean = false): Long = createStatement().use { stmt ->
        val suffix = if (lock) " FOR UPDATE" else ""
        stmt.executeQuery("SELECT fetched_at FROM fuel_feed$suffix").use { rs ->
            check(rs.next())
            rs.getLong(1)
        }
    }

    fun lastUpdate() = query { timestamp() }

    // One atomic publication, even with multiple API replicas. A truncated
    // feed must never erase the last good national catalog.
    fun publish(rows: List<FuelStation>, fetchedAt: Long) = query {
        if (timestamp(true) >= fetchedAt) return@query
        val count = createStatement().use { stmt ->
            stmt.executeQuery("SELECT count(*) FROM fuel_stations").use { it.next(); it.getInt(1) }
        }
        require(rows.size >= 5000 && rows.size >= count * 0.85 && rows.distinctBy { it.id }.size == rows.size)
        prepareStatement("""
            INSERT INTO fuel_stations(id, lat, lon, payload) VALUES (?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET lat=excluded.lat, lon=excluded.lon, payload=excluded.payload
            WHERE fuel_stations.payload IS DISTINCT FROM excluded.payload
        """.trimIndent()).use { stmt ->
            rows.chunked(500).forEach { batch ->
                batch.forEach { station ->
                    stmt.setLong(1, station.id)
                    stmt.setDouble(2, station.point[1])
                    stmt.setDouble(3, station.point[0])
                    stmt.setString(4, json.encodeToString(station))
                    stmt.addBatch()
                }
                stmt.executeBatch()
            }
        }
        prepareStatement("DELETE FROM fuel_stations WHERE NOT (id = ANY (?))").use {
            it.setArray(1, createArrayOf("bigint", rows.map { s -> s.id }.toTypedArray()))
            it.executeUpdate()
        }
        prepareStatement("UPDATE fuel_feed SET fetched_at=?").use {
            it.setLong(1, fetchedAt)
            it.executeUpdate()
        }
        Unit
    }

    fun station(id: Long): FuelStation? = query {
        prepareStatement("SELECT payload FROM fuel_stations WHERE id=?").use {
            it.setLong(1, id)
            it.executeQuery().use { rs -> if (rs.next()) json.decodeFromString<FuelStation>(rs.getString(1)) else null }
        }
    }

    // Overlapping windows around coarse route samples. The phone applies
    // the precise radius and the remaining-journey filter locally.
    fun search(centers: List<List<Double>>): FuelCatalog = query {
        val filter = centers.joinToString(" OR ") { "(lat BETWEEN ? AND ? AND lon BETWEEN ? AND ?)" }
        val rows = mutableListOf<FuelStation>()
        val time = timestamp()
        prepareStatement("SELECT payload FROM fuel_stations WHERE $filter").use { stmt ->
            centers.forEachIndexed { i, (lon, lat) ->
                stmt.setDouble(4*i+1, lat - .16)
                stmt.setDouble(4*i+2, lat + .16)
                stmt.setDouble(4*i+3, lon - .26)
                stmt.setDouble(4*i+4, lon + .26)
            }
            stmt.executeQuery().use { rs ->
                while (rs.next()) rows += json.decodeFromString<FuelStation>(rs.getString(1))
            }
        }
        FuelCatalog(time, rows)
    }
}
