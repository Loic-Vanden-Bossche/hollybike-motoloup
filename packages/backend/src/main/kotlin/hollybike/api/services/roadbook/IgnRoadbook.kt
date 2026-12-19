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
internal data class IgnStep(val distance: Double, val attributes: Map<String, String?> = emptyMap())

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
            calculateDistance(listOf(shape.last(), input.end)) > 150) return null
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
        return Candidate(shape, distance, duration, (rural / distance).coerceIn(0.0, 1.0))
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
