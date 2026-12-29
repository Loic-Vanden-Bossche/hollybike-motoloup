package hollybike.api.services.roadbook

import hollybike.api.services.fuel.validPoint
import hollybike.api.types.journey.calculateDistance
import io.ktor.client.HttpClient
import io.ktor.client.request.parameter
import io.ktor.client.request.prepareGet
import io.ktor.client.request.header
import io.ktor.client.statement.bodyAsChannel
import io.ktor.http.isSuccess
import io.ktor.utils.io.readBuffer
import kotlinx.io.readByteArray
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import java.net.URI
import kotlin.math.abs
import kotlin.math.roundToInt

internal class CycleUnavailable : RuntimeException()

@Serializable
internal data class Terrain(
    val from: Int, val to: Int, val surface: String, val kind: String, val technical: String?,
)

@Serializable
internal data class CycleLeg(
    val variant: String, val ascent: Int?, val cyclePercent: Int?, val knownPercent: Int,
    val terrain: List<Terrain>, val elevations: List<Double?>,
)

// Server-owned profiles. A request can never name an arbitrary BRF or ask for a car route.
internal fun LegRequest.brouterParams(): Map<String, String> = buildMap {
    require(valid() && activity != "moto")
    val profileName = when (activity) {
        "road" -> if (variant == "cycleways") "fastbike-verylowtraffic" else "fastbike"
        "leisure", "hybrid" -> "trekking"
        "gravel" -> "gravel"
        "mtb" -> "mtb"
        else -> throw IllegalArgumentException()
    }
    put("profile", profileName)
    put("lonlats", start.joinToString(",") + "|" + end.joinToString(","))
    put("format", "geojson")
    put("timode", "3")
    put("profile:processUnusedTags", "true")
    put("profile:allow_steps", (technical == "hard" && activity in setOf("gravel", "mtb")).toString())
    put("profile:considerTurnRestrictions", "true")
    if (avoid.isNotEmpty()) put("nogos", avoid.joinToString("|") { it.joinToString(",") + ",200" })
    when (profileName) {
        "trekking" -> {
            put("profile:avoid_unsafe", (activity == "leisure" || variant == "cycleways").toString())
            put("profile:stick_to_cycleroutes", (variant == "cycleways").toString())
        }
        "gravel" -> {
            put("profile:prefer_unpaved_paths", ((trailPercent ?: 50) >= 50).toString())
            put("profile:prefer_cycle_routes", (variant == "cycleways").toString())
            put("profile:avoid_steep_inclines", (variant == "flat" || technical == "easy").toString())
        }
        "mtb" -> {
            put("profile:path_preference", ((trailPercent ?: 80) / 4.0).toString())
            put("profile:cycleroutes_pref", if (variant == "cycleways") "1.0" else "0.2")
            put("profile:hills", if (variant == "flat") "2" else "0")
        }
    }
    if (variant == "flat") {
        put("profile:consider_elevation", "true")
        put("profile:uphillcost", "120")
    }
}

internal class CycleRouting(
    private val client: HttpClient,
    url: String? = System.getenv("HOLLYBIKE_BROUTER_URL"),
) {
    // Opt in to a trusted instance. Never forward a user token, user ID or session cookie.
    private val endpoint = url?.trim()?.takeIf { it.isNotEmpty() }?.let {
        val uri = URI(it)
        require(uri.scheme in setOf("http", "https") && uri.host != null &&
            uri.userInfo == null && uri.query == null && uri.fragment == null)
        it
    }

    suspend fun route(input: LegRequest): RoadLeg? {
        val destination = endpoint ?: throw CycleUnavailable()
        val params = input.brouterParams()
        return client.prepareGet(destination) {
            header("User-Agent", "HollyBike/1.0")
            // Profile overrides are numeric even for boolean BRF switches.
            for ((key, value) in params) parameter(key, when (value) {
                "true" -> "1"
                "false" -> "0"
                else -> value
            })
        }.execute { response ->
            if (response.status.value in listOf(400, 404, 422)) return@execute null
            check(response.status.isSuccess())
            val bytes = response.bodyAsChannel().readBuffer(6_291_457L).readByteArray()
            check(bytes.size <= 6_291_456)
            decodeCycleLeg(input, bytes.decodeToString())
        }
    }
}

private fun String.tags() = split(' ').filter { '=' in it }.associate {
    it.substringBefore('=') to it.substringAfter('=')
}

private fun Map<String, String>.blocked(): Boolean {
    val bicycle = get("bicycle")
    val allowed = bicycle in setOf("yes", "permissive", "designated", "official")
    if (get("highway") in setOf("motorway", "motorway_link", "construction", "proposed") ||
        get("motorroad") == "yes" || bicycle in setOf("no", "private", "use_sidepath")) return true
    if (!allowed && (get("access") in setOf("no", "private") || get("vehicle") in setOf("no", "private"))) return true
    val direction = get("oneway:bicycle") ?: get("oneway")
    val reverse = get("reversedirection") == "yes"
    val wrongWay = if (reverse) direction in setOf("yes", "1", "true") else direction == "-1"
    return wrongWay && entries.none { (key, value) -> key.startsWith("cycleway") && value.startsWith("opposite") }
}

private fun Map<String, String>.segment(from: Int, to: Int): Terrain {
    val highway = get("highway")
    val kind = when {
        highway == "steps" -> "steps"
        get("bicycle") == "dismount" || highway in setOf("footway", "pedestrian") &&
            get("bicycle") !in setOf("yes", "permissive", "designated") -> "walk"
        highway == "cycleway" || entries.any { (key, value) ->
            key in setOf("cycleway", "cycleway:left", "cycleway:right", "cycleway:both") &&
                value in setOf("lane", "track", "opposite_lane", "opposite_track")
        } -> "cycleway"
        highway in setOf("path", "track", "bridleway") -> "trail"
        highway == null -> "unknown"
        else -> "road"
    }
    val surface = get("surface")?.takeIf { it.length in 1..50 && it != "unknown" } ?: "unknown"
    val scale = get("mtb:scale")?.firstOrNull()?.digitToIntOrNull()
    val technical = when {
        kind == "steps" || scale != null && scale >= 2 ||
            get("smoothness") in setOf("very_bad", "horrible", "very_horrible", "impassable") -> "hard"
        kind == "walk" || scale == 1 || get("smoothness") in setOf("bad", "intermediate") -> "moderate"
        scale == 0 || get("smoothness") in setOf("good", "excellent") -> "easy"
        else -> null
    }
    return Terrain(from, to, surface, kind, technical)
}

private fun JsonArray.column(index: Int) = getOrNull(index)?.jsonPrimitive?.contentOrNull
private fun JsonObject.int(key: String) = get(key)?.jsonPrimitive?.intOrNull

internal fun decodeCycleLeg(input: LegRequest, source: String): RoadLeg? {
    val features = Json.parseToJsonElement(source).jsonObject["features"]?.jsonArray ?: return null
    val feature = features.singleOrNull()?.jsonObject ?: return null
    val geometry = feature["geometry"]?.jsonObject ?: return null
    val properties = feature["properties"]?.jsonObject ?: return null
    if (geometry["type"]?.jsonPrimitive?.content != "LineString") return null
    val raw = geometry["coordinates"]?.jsonArray ?: return null
    if (raw.size !in 2..30_000) return null
    val elevations = mutableListOf<Double?>()
    val shape = raw.map {
        val row = it.jsonArray
        val point = row.take(2).map { v -> v.jsonPrimitive.doubleOrNull ?: return null }
        if (!point.validPoint()) return null
        elevations.add(row.column(2)?.toDoubleOrNull()?.takeIf { z -> z in -450.0..9000.0 })
        point
    }
    val meters = properties.int("track-length") ?: return null
    val length = calculateDistance(shape)
    if (meters !in 10..400000 || abs(length - meters) > maxOf(15.0, meters * 0.15) ||
        calculateDistance(listOf(shape.first(), input.start)) > 150 ||
        calculateDistance(listOf(shape.last(), input.end)) > (if (input.automaticTarget) 3000 else 150)) return null
    val seconds = input.kph?.let { (meters * 3.6 / it).roundToInt() } ?: properties.int("total-time") ?: return null
    if (seconds !in 1..604800) return null
    if (input.avoid.isNotEmpty()) {
        val route = Candidate(shape, length, seconds.toDouble(), 0.0)
        if (!input.avoid.all(route::clears)) return null
    }

    // BRouter reports each stretch by its final vertex in microdegrees.
    // Always advance forwards so a repeated junction on a loop stays unambiguous.
    val messages = properties["messages"]?.jsonArray ?: return null
    val columns = messages.firstOrNull()?.jsonArray?.map { it.jsonPrimitive.content } ?: return null
    val lon = columns.indexOf("Longitude")
    val lat = columns.indexOf("Latitude")
    val ways = columns.indexOf("WayTags")
    val nodes = columns.indexOf("NodeTags")
    if (minOf(lon, lat, ways) < 0 || messages.size < 2) return null
    val terrain = mutableListOf<Terrain>()
    var cursor = 0
    var cycleways = 0.0
    var known = 0.0
    for (message in messages.drop(1)) {
        val row = message.jsonArray
        val x = row.column(lon)?.toIntOrNull() ?: return null
        val y = row.column(lat)?.toIntOrNull() ?: return null
        val tags = row.column(ways).orEmpty().tags()
        if (tags.blocked() || row.column(nodes).orEmpty().tags().blocked()) return null
        val start = cursor
        while (cursor < shape.lastIndex) {
            cursor++
            val point = shape[cursor]
            if ((point[0] * 1e6).roundToInt() == x && (point[1] * 1e6).roundToInt() == y) break
        }
        if (cursor == start || (shape[cursor][0] * 1e6).roundToInt() != x ||
            (shape[cursor][1] * 1e6).roundToInt() != y) return null
        val segment = tags.segment(start, cursor)
        if (segment.kind == "steps" && (input.activity !in setOf("gravel", "mtb") || input.technical != "hard")) return null
        if (input.technical == "easy" && segment.technical in setOf("moderate", "hard") ||
            input.technical == "moderate" && segment.technical == "hard") return null
        val distance = calculateDistance(shape.subList(start, cursor + 1))
        if (segment.kind != "unknown") known += distance
        if (segment.kind == "cycleway") cycleways += distance
        val previous = terrain.lastOrNull()
        if (previous != null && previous.copy(from = start, to = cursor) == segment) {
            terrain[terrain.lastIndex] = previous.copy(to = cursor)
        } else terrain.add(segment)
    }
    if (cursor != shape.lastIndex) return null
    val ascent = properties.int("filtered ascend")?.takeIf { it >= 0 && elevations.all { z -> z != null } }
    val cycle = CycleLeg(input.variant ?: "direct", ascent,
        if (known == 0.0) null else (100 * cycleways / length).roundToInt().coerceIn(0, 100),
        (100 * known / length).roundToInt().coerceIn(0, 100), terrain, elevations)
    val junctions = properties["voicehints"]?.jsonArray.orEmpty().mapNotNull { hint ->
        val index = hint.jsonArray.column(0)?.toIntOrNull()?.takeIf { it in 1 until shape.lastIndex }
        index?.let { RoadJunction(it, "", hint.jsonArray.column(2)?.toIntOrNull() != 0) }
    }
    return RoadLeg(shape, meters, seconds, 1, ascent != null, junctions, cycle)
}
