package hollybike.api.services.roadbook

import hollybike.api.services.fuel.validPoint
import io.ktor.client.HttpClient
import io.ktor.client.request.prepareGet
import io.ktor.client.statement.bodyAsChannel
import io.ktor.http.HttpStatusCode
import io.ktor.utils.io.readBuffer
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.io.readByteArray
import kotlinx.serialization.Serializable
import org.w3c.dom.Element
import java.time.Instant
import javax.xml.XMLConstants
import javax.xml.parsers.DocumentBuilderFactory

private const val feed = "https://tipi.bison-fute.gouv.fr/bison-fute-ouvert/publicationsDIR/Evenementiel-DIR/grt/RRN/content.xml"
private const val maxBytes = 8_000_000L

@Serializable
internal data class RoadNotice(
    val kind: String,
    val points: List<List<Double>>,
    val place: String,
    val details: String,
    val updated: Long,
    val start: Long,
    val end: Long?,
)

@Serializable
internal data class RoadBulletin(val published: Long, val notices: List<RoadNotice>)

// A single public snapshot for all accounts. Neither routes nor rider coordinates
// leave the device for the traffic lookup. All timestamps are epoch seconds.
internal class RoadConditions(private val download: suspend () -> ByteArray) {
    constructor(client: HttpClient) : this({
        client.prepareGet(feed).execute { response ->
            check(response.status == HttpStatusCode.OK)
            response.bodyAsChannel().readBuffer(maxBytes + 1).readByteArray()
        }
    })

    private val lock = Mutex()
    private var nextAttempt = 0L
    private var last: RoadBulletin? = null

    suspend fun current(now: Long = Instant.now().epochSecond): RoadBulletin? = lock.withLock {
        if (now >= nextAttempt) {
            try {
                val bulletin = readBulletin(download())
                check(bulletin.published in now - 3600..now + 300)
                if (bulletin.published >= (last?.published ?: 0)) last = bulletin
                nextAttempt = now + 180
            } catch (_: Exception) {
                currentCoroutineContext().ensureActive()
                nextAttempt = now + 30
            }
        }
        last?.takeIf { it.published in now - 3600..now + 300 }
    }
}

private fun Element.nodes(name: String): List<Element> {
    val result = getElementsByTagNameNS("*", name)
    return List(result.length) { result.item(it) as Element }
}

private fun Element.text(name: String) = nodes(name).firstOrNull()?.textContent?.trim().orEmpty()
private fun Element.time(name: String) = runCatching { Instant.parse(text(name)).epochSecond }.getOrNull()

internal fun readBulletin(bytes: ByteArray): RoadBulletin {
    require(bytes.size in 1..maxBytes)
    val builder = DocumentBuilderFactory.newDefaultNSInstance().apply {
        setFeature(XMLConstants.FEATURE_SECURE_PROCESSING, true)
        setFeature("http://apache.org/xml/features/disallow-doctype-decl", true)
        setAttribute(XMLConstants.ACCESS_EXTERNAL_DTD, "")
        setAttribute(XMLConstants.ACCESS_EXTERNAL_SCHEMA, "")
    }.newDocumentBuilder()
    val publication = builder.parse(bytes.inputStream()).documentElement.nodes("payloadPublication").single()
    val published = requireNotNull(publication.time("publicationTime"))
    val records = publication.nodes("situation")
        .filter { it.text("informationStatus") == "real" && it.text("confidentiality") == "noRestriction" }
        .flatMap { it.nodes("situationRecord") }
    // A changed schema or a broken feed must never appear to be a clear road.
    require(records.isNotEmpty())
    val notices = records.mapNotNull { it.toNotice(published) }.distinct()
    require(notices.isNotEmpty())
    return RoadBulletin(published, notices)
}

private fun Element.toNotice(published: Long): RoadNotice? {
    if (text("validityStatus") == "suspended" || text("confidentiality") == "restricted") return null
    val vehicles = nodes("vehicleType").map { it.textContent }
    if (vehicles.isNotEmpty() && vehicles.none { it in setOf("anyVehicle", "motorcycle", "twoWheeledVehicle") }) return null
    val start = time("overallStartTime") ?: return null
    val end = time("overallEndTime")
    if (end == null && text("overallEndTime").isNotEmpty() || end != null && end < maxOf(start, published)) return null
    val updated = time("situationRecordVersionTime") ?: return null
    val points = nodes("pointCoordinates").mapNotNull { point ->
        val lon = point.text("longitude").toDoubleOrNull() ?: return@mapNotNull null
        val lat = point.text("latitude").toDoubleOrNull() ?: return@mapNotNull null
        listOf(lon, lat).takeIf { it.validPoint() }
    }.distinct()
    if (points.isEmpty()) return null
    val management = text("roadOrCarriagewayOrLaneManagementType")
    val type = getAttributeNS(XMLConstants.W3C_XML_SCHEMA_INSTANCE_NS_URI, "type").substringAfter(':')
    val surface = text("weatherRelatedRoadConditionType").ifBlank { text("nonWeatherRelatedRoadConditionType") }
    val traffic = text("abnormalTrafficType")
    val kind = when {
        management == "closedPermanentlyForTheWinter" -> "winter"
        management in setOf("roadClosed", "carriagewayClosures", "roadBlocked", "bridgeClosed", "tunnelClosed") -> "closed"
        surface == "impassable" || text("trafficStatus") == "impossible" -> "blocked"
        type == "MaintenanceWorks" || type == "ConstructionWorks" -> "works"
        management in setOf("laneClosures", "singleAlternateLineTraffic", "contraflow", "narrowLanes") -> "lanes"
        surface in setOf("blackIce", "ice", "iceBuildUp", "icyPatches", "freezingRain") -> "ice"
        surface.contains("snow", true) -> "snow"
        surface == "looseChippings" -> "gravel"
        surface == "oilOnRoad" || surface == "dieselOnRoad" -> "oil"
        surface.isNotEmpty() -> "surface"
        type == "Accident" -> "accident"
        type == "AnimalPresenceObstruction" -> "animals"
        type.endsWith("Obstruction") -> "obstacle"
        traffic == "stationaryTraffic" || traffic == "queuingTraffic" || text("trafficStatus") == "congested" -> "congestion"
        traffic == "slowTraffic" || traffic == "heavyTraffic" -> "slow"
        else -> return null
    }
    fun names(key: String) = nodes("name").filter { it.text("tpegOtherPointDescriptorType") == key }
        .map { it.text("value") }.distinct().filter { it.isNotBlank() }.joinToString(" – ")
    val road = names("linkName").ifBlank { text("roadNumber") }
    val place = listOf(road, names("townName")).filter { it.isNotBlank() }.joinToString(" · ")
    // Publish only public descriptions, never internal notes or operator identifiers.
    val description = nodes("generalPublicComment").firstOrNull {
        it.text("commentType") == "description" && it.text("value") != "La mesure est obligatoire"
    }?.text("value").orEmpty().replace(Regex("\\s+"), " ").take(320)
    val periods = nodes("validPeriod").map { it.text("value") } +
        nodes("exceptionPeriod").map { "Sauf " + it.text("value") }
    val detail = (listOf(description) + periods).filter { it.isNotBlank() }.distinct().joinToString(" · ")
    return RoadNotice(kind, points, place.take(140), detail.take(500), updated, start, end)
}
