package hollybike.api.services.workshop

import hollybike.api.json
import hollybike.api.services.group.GroupConflict
import hollybike.api.types.journey.*
import kotlinx.serialization.json.*
import kotlin.math.ceil
import kotlin.math.roundToInt

internal const val TRACK_LIMIT = 6 * 1024 * 1024

private fun GeoJson.lines(): Lines = when (this) {
    is Feature -> geometry?.lines().orEmpty()
    is FeatureCollection -> features.flatMap { it.lines() }
    is GeometryCollection -> geometries.flatMap { it.lines() }
    is LineString -> listOf(coordinates)
    is MultiLineString -> coordinates
    else -> emptyList()
}

internal fun speedFor(activity: String) = when (activity) {
    "moto" -> 52
    "road" -> 24
    "gravel" -> 18
    "mtb" -> 12
    "leisure" -> 14
    else -> 17
}

internal fun travelMinutes(meters: Int, speed: Int) = ceil(meters * .06 / speed).toInt()

private fun JsonElement?.scalar() = this as? JsonPrimitive

/** Preview coordinates are a bounded projection, not the GPX used for navigation.
 * A break in a recording always stays a break in the overlay. */
internal class WorkshopTrack private constructor(val source: GeoJson, val lines: Lines) {
    private val properties = (source as? Feature)?.properties
    private val book = properties?.get("roadbook") as? JsonObject
    private val document = book?.get("doc") as? JsonObject
    private val sections = book?.get("sections") as? JsonArray
    private val stops = (document?.get("stops") as? JsonArray)?.mapNotNull { it as? JsonObject }.orEmpty()
    val activity = (document?.get("activity") ?: properties?.get("activity")).scalar()?.contentOrNull
    private val seconds = sections?.map { (it as? JsonObject)?.get("seconds").scalar()?.doubleOrNull }
        ?.takeIf { it.isNotEmpty() && it.all { s -> s != null && s in 0.0..86400.0 } }
        ?.filterNotNull()?.sum()?.takeIf { it in 1.0..604800.0 }
    val meters = lines.sumOf { calculateDistance(it) }.roundToInt()

    fun preview(): Lines {
        val stride = ceil(lines.sumOf { it.size } / 360.0).toInt().coerceAtLeast(1)
        return lines.take(160).map { line ->
            line.filterIndexed { i, _ -> i % stride == 0 || i == line.lastIndex }.map { it.take(2) }
        }
    }

    fun summary(id: Int, name: String, activity: String, override: List<Int>?): Variant {
        val pauses = override ?: stops.map { (it["pause"].scalar()?.intOrNull ?: 0).coerceIn(0, 360) }
        val minutes = seconds?.let { ceil(it / 60).toInt() } ?: travelMinutes(meters, speedFor(activity))
        val landmarks = stops.take(24).mapIndexedNotNull { index, stop ->
            val xy = stop["point"] as? JsonArray ?: return@mapIndexedNotNull null
            val lon = xy.getOrNull(0).scalar()?.doubleOrNull ?: return@mapIndexedNotNull null
            val lat = xy.getOrNull(1).scalar()?.doubleOrNull ?: return@mapIndexedNotNull null
            if (lon !in -180.0..180.0 || lat !in -90.0..90.0) return@mapIndexedNotNull null
            val title = stop["name"].scalar()?.contentOrNull?.take(100) ?: "Passage ${index + 1}"
            WorkshopStop(title, listOf(lon, lat), pauses.getOrNull(index) ?: 0)
        }
        return Variant(id, name, meters, minutes, pauses, preview(), landmarks)
    }

    fun validate(activity: String, pauses: List<Int>?) {
        require(meters in 1..5_000_000 && lines.size <= 160)
        require(stops.isEmpty() || stops.size in 2..24)
        require(this.activity == null || this.activity == activity)
        if (!pauses.isNullOrEmpty()) {
            require(pauses.size == stops.size && pauses.all { it in 0..180 })
        }
    }

    // Only named stops that actually offer refuelling for this activity split the gap.
    fun supplies(activity: String): List<Int> {
        val points = mutableListOf<Int>()
        var distance = 0.0
        for ((i, section) in (sections ?: return emptyList()).withIndex()) {
            val length = (section as? JsonObject)?.get("meters").scalar()?.doubleOrNull ?: return emptyList()
            if (length !in 0.0..5_000_000.0) return emptyList()
            distance += length
            val kind = stops.getOrNull(i + 1)?.get("kind").scalar()?.contentOrNull
            if (if (activity == "moto") kind == "fuel" else kind == "water" || kind == "food") {
                points.add(distance.roundToInt().coerceAtMost(meters))
            }
        }
        return points
    }

    fun gpx(name: String, activity: String, version: Int): ByteArray = buildString {
        val safe = name.filter { !it.isISOControl() }.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
        append("""<?xml version="1.0" encoding="UTF-8"?><gpx version="1.1" creator="HollyBike" xmlns="http://www.topografix.com/GPX/1/1">""")
        append("<trk><name>$safe · v$version</name><type>$activity</type>")
        for (line in lines) {
            append("<trkseg>")
            for (p in line) {
                append("""<trkpt lat="${p[1]}" lon="${p[0]}">""")
                p.getOrNull(2)?.takeIf { it.isFinite() }?.let { append("<ele>$it</ele>") }
                append("</trkpt>")
            }
            append("</trkseg>")
        }
        append("</trk></gpx>")
    }.encodeToByteArray()

    companion object {
        fun read(bytes: ByteArray): WorkshopTrack {
            if (bytes.size !in 1..TRACK_LIMIT) throw GroupConflict()
            val source = json.decodeFromString<GeoJson>(bytes.decodeToString())
            val lines = source.lines().filter { it.size >= 2 }
            require(lines.isNotEmpty() && lines.all { line ->
                line.all { p -> p.size >= 2 && p[0] in -180.0..180.0 && p[1] in -90.0..90.0 }
            })
            return WorkshopTrack(source, lines)
        }
    }
}
