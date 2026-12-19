package hollybike.api.services.fuel

import hollybike.api.json
import io.ktor.client.HttpClient
import io.ktor.client.request.get
import io.ktor.client.request.parameter
import io.ktor.client.statement.bodyAsText
import io.ktor.http.isSuccess
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.Serializable
import kotlin.math.*

@Serializable
internal data class FuelTrip(
    val stationId: Long,
    val start: List<Double>,
    val avoidHighway: Boolean = false,
    // Both omitted for a simple access route from the user's current fix.
    val via: List<Double>? = null,
    val end: List<Double>? = null,
) {
    fun valid() = stationId > 0 && start.validPoint() && (
        (end == null && via == null) ||
            (end != null && via != null && end.validPoint() && via.validPoint() &&
                meters(start, via) <= 3000 && meters(via, end) <= 3000)
        )
}

private fun meters(a: List<Double>, b: List<Double>) = 111195 * hypot(
    (a[0] - b[0]) * cos(Math.toRadians((a[1] + b[1]) / 2)), a[1] - b[1],
)

@Serializable
internal data class FuelRoute(
    val meters: Int, val seconds: Int, val shape: List<List<Double>>,
    val extraMeters: Int?, val extraSeconds: Int?,
    val toPumpMeters: Int,
)

@Serializable
internal data class RoadGeometry(val coordinates: List<List<Double>>)

@Serializable
internal data class RoadLeg(val distance: Double, val duration: Double, val end: String)

@Serializable
internal data class RoadPath(
    val distance: Double, val duration: Double, val geometry: RoadGeometry, val portions: List<RoadLeg>,
)

internal class FuelRouting(
    private val request: suspend (List<Double>, List<Double>, List<Double>?, Boolean) -> RoadPath,
) {
    // Groups often ride the same GPX. Reuse detours between the same planned
    // anchors for a short time, never an access route from a rider's GPS fix.
    private val shared = LinkedHashMap<FuelTrip, Pair<Long, FuelRoute>>(64, .75f, true)
    private val locks = Array(32) { Mutex() }

    suspend fun calculate(trip: FuelTrip, station: FuelStation): FuelRoute? {
        if (trip.via == null) return compute(trip, station)
        if (trip.avoidHighway && station.highway) return null
        return locks[trip.hashCode().and(31)].withLock {
            val hit = synchronized(shared) { shared[trip] }
            if (hit != null && System.nanoTime() - hit.first < 600_000_000_000L) return@withLock hit.second
            val result = compute(trip, station) ?: return@withLock null
            if (result.shape.size < 3000) synchronized(shared) {
                shared[trip] = System.nanoTime() to result
                if (shared.size > 128) shared.remove(shared.keys.first())
            }
            result
        }
    }

    private suspend fun compute(trip: FuelTrip, station: FuelStation): FuelRoute? {
        val pump = station.point
        if (!trip.valid() || (trip.avoidHighway && station.highway)) return null
        if (meters(pump, trip.via ?: trip.start) > (if (trip.via == null) 11000 else 4000)) return null

        suspend fun route(to: List<Double>, stop: List<Double>?): RoadPath? {
            val path = request(trip.start, to, stop, trip.avoidHighway)
            val shape = path.geometry.coordinates
            if (shape.size < 2 || shape.any { !it.validPoint() } ||
                meters(shape.first(), trip.start) > 200 || meters(shape.last(), to) > 200) return null
            // Do not advertise a route that snapped to a distant road or skipped the stop.
            if (stop != null && (path.portions.size != 2 ||
                meters(path.portions.first().end.split(',').map(String::toDouble), stop) > 200)) return null
            return path
        }

        val end = trip.end
        val withStop = route(end ?: pump, if (end != null) pump else null) ?: return null
        val access = if (end == null) withStop.distance else withStop.portions.first().distance
        if (!access.isFinite() || access !in 0.0..withStop.distance) return null
        val baseline = if (end != null) {
            val mid = requireNotNull(trip.via)
            // Preserve a bend in the planned road instead of letting the
            // reference route cut straight across it.
            val keepMid = min(meters(trip.start, mid), meters(mid, end)) > 30
            route(end, mid.takeIf { keepMid }) ?: return null
        } else null
        return FuelRoute(
            withStop.distance.roundToInt(), withStop.duration.roundToInt(), withStop.geometry.coordinates,
            baseline?.let { (withStop.distance - it.distance).roundToInt() },
            baseline?.let { (withStop.duration - it.duration).roundToInt() },
            access.roundToInt(),
        )
    }
}

/** IGN Géoplateforme allows five requests per second per outgoing IP. */
internal object IgnGate {
    private val gate = Mutex()
    private var next = 0L

    suspend fun awaitSlot() {
        gate.withLock {
            delay(((next - System.nanoTime()) / 1_000_000).coerceAtLeast(0))
            next = System.nanoTime() + 260_000_000
        }
    }
}

internal class IgnRoutes(private val client: HttpClient) {
    suspend fun fetch(start: List<Double>, end: List<Double>, via: List<Double>?, avoid: Boolean): RoadPath {
        IgnGate.awaitSlot()
        val response = client.get("https://data.geopf.fr/navigation/itineraire") {
            parameter("resource", "bdtopo-osrm")
            parameter("profile", "car")
            parameter("optimization", "fastest")
            parameter("start", start.joinToString(","))
            parameter("end", end.joinToString(","))
            if (via != null) parameter("intermediates", via.joinToString(","))
            if (avoid) parameter("constraints",
                """{"constraintType":"banned","key":"wayType","operator":"=","value":"autoroute"}""")
            parameter("getSteps", "false")
            parameter("getBbox", "false")
            parameter("distanceUnit", "meter")
            parameter("timeUnit", "second")
        }
        check(response.status.isSuccess())
        return json.decodeFromString(response.bodyAsText())
    }
}
