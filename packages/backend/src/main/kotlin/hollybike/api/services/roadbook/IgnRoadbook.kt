package hollybike.api.services.roadbook

import hollybike.api.json
import hollybike.api.services.fuel.IgnGate
import hollybike.api.services.fuel.RoadGeometry
import hollybike.api.services.fuel.validPoint
import hollybike.api.types.journey.calculateDistance
import io.ktor.client.HttpClient
import io.ktor.client.request.get
import io.ktor.client.request.parameter
import io.ktor.client.statement.bodyAsText
import io.ktor.http.isSuccess
import kotlinx.serialization.Serializable

@Serializable
internal data class IgnStep(
    val distance: Double,
    val attributes: Map<String, String?> = emptyMap(),
    val geometry: RoadGeometry? = null,
) {
    val circle get() = attributes["nature"] == "Rond-point"
    val road get() = listOf("cpx_numero", "nom_1_gauche", "nom_1_droite")
        .firstNotNullOfOrNull { key -> attributes[key]?.trim()?.takeIf { it.isNotEmpty() } }
        .orEmpty().take(80)
}

// Keep the exact vertex on the chosen geometry, including the second pass
// through the same junction on a loop. A junction is not a turn instruction.
private fun junctions(shape: List<List<Double>>, steps: List<IgnStep>): List<RoadJunction> {
    val result = mutableListOf<RoadJunction>()
    var cursor = 0
    var roundabout = false
    var road = ""
    for ((i, step) in steps.withIndex()) {
        val point = step.geometry?.coordinates?.firstOrNull() ?: return emptyList()
        while (cursor < shape.size && shape[cursor] != point) cursor++
        if (cursor >= shape.size) return emptyList()
        val name = step.road
        val entering = step.circle && !roundabout
        if (cursor in 1 until shape.lastIndex && (entering || !step.circle && !roundabout && name != road)) {
            var next = i
            while (next < steps.size && steps[next].circle) next++
            result.add(RoadJunction(cursor, steps.getOrNull(next)?.road.orEmpty(), entering))
        }
        road = name
        roundabout = step.circle
        if (step.distance > 0) cursor++
    }
    return result
}

@Serializable
internal data class IgnPortion(val steps: List<IgnStep>)

@Serializable
internal data class IgnPath(
    val distance: Double,
    val duration: Double,
    val geometry: RoadGeometry,
    val portions: List<IgnPortion>,
) {
    fun checked(input: LegRequest): Candidate? {
        val shape = geometry.coordinates
        if (shape.size !in 2..30000 || shape.any { !it.validPoint() } ||
            distance !in 10.0..400000.0 || duration !in 1.0..86400.0 ||
            calculateDistance(listOf(shape.first(), input.start)) > 150 ||
            calculateDistance(listOf(shape.last(), input.end)) > (if (input.automaticTarget) 3000 else 150)) return null
        val steps = portions.flatMap { it.steps }
        if (steps.isEmpty() || steps.any { !it.distance.isFinite() || it.distance < 0 }) return null
        val covered = steps.sumOf { it.distance }
        if (kotlin.math.abs(covered - distance) > maxOf(2.0, steps.size * .11)) return null
        var rural = 0.0
        for (step in steps) {
            val attr = step.attributes
            // PGR does not expose a toll ban. Check every section instead,
            // including bridges, and reject missing access data when requested.
            if (input.avoidTolls && attr["acces_vehicule_leger"] != "Libre") return null
            val highway = attr["cpx_classement_administratif"]
            if (input.avoidHighways && (highway == null || highway.equals("Autoroute", true))) return null
            if (attr["urbain"] == "f" && attr["nature"] != "Type autoroutier") rural += step.distance
        }
        return Candidate(shape, distance, duration, (rural / distance).coerceIn(0.0, 1.0), junctions(shape, steps))
    }
}

@Serializable
private data class Altitude(val z: Double)

@Serializable
private data class Profile(val elevations: List<Altitude>)

internal class IgnRoadbook(private val client: HttpClient) {
    suspend fun route(input: LegRequest, variant: Variant): Candidate? {
        val rules = buildList {
            if (input.avoidHighways || variant == Variant.Secondary) {
                add("""{"constraintType":"banned","key":"waytype","operator":"=","value":"autoroute"}""")
            }
            if (variant == Variant.Secondary) {
                add("""{"constraintType":"prefer","key":"cpx_classement_administratif","operator":"=","value":"departementale"}""")
            }
        }
        IgnGate.awaitSlot()
        val response = client.get("https://data.geopf.fr/navigation/itineraire") {
            parameter("resource", "bdtopo-pgr")
            parameter("profile", "car")
            parameter("optimization", if (variant == Variant.Short) "shortest" else "fastest")
            parameter("start", input.start.joinToString(","))
            parameter("end", input.end.joinToString(","))
            if (rules.isNotEmpty()) parameter("constraints", rules.joinToString("|"))
            parameter("getSteps", "true")
            parameter("getBbox", "false")
            parameter("distanceUnit", "meter")
            parameter("timeUnit", "second")
            parameter("waysAttributes", "acces_vehicule_leger|urbain|nature|cpx_classement_administratif")
        }
        if (response.status.value in listOf(400, 404, 422)) return null
        check(response.status.isSuccess())
        return json.decodeFromString<IgnPath>(response.bodyAsText()).checked(input)
    }

    suspend fun elevations(points: List<List<Double>>): List<Double>? {
        IgnGate.awaitSlot()
        val result = client.get("https://data.geopf.fr/altimetrie/1.0/calcul/alti/rest/elevation.json") {
            parameter("resource", "ign_rge_alti_wld")
            parameter("lon", points.joinToString("|") { it[0].toString() })
            parameter("lat", points.joinToString("|") { it[1].toString() })
        }
        if (!result.status.isSuccess()) return null
        return json.decodeFromString<Profile>(result.bodyAsText()).elevations.map { it.z }
    }
}
