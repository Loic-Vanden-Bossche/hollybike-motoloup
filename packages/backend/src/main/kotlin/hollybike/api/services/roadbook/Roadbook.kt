package hollybike.api.services.roadbook

import hollybike.api.services.fuel.validPoint
import hollybike.api.types.journey.calculateDistance
import kotlinx.coroutines.*
import kotlinx.serialization.Serializable
import kotlin.math.*

@Serializable
internal data class LegRequest(
    val start: List<Double>,
    val end: List<Double>,
    val profile: String,
    val avoidHighways: Boolean,
    val avoidTolls: Boolean,
    val avoid: List<List<Double>> = emptyList(),
    val activity: String = "moto",
    val variant: String? = null,
    val trailPercent: Int? = null,
    val technical: String? = null,
    val kph: Double? = null,
    // This flag never comes from the network. Only a generated, optional
    // target may snap farther away. The next leg starts at the routed end.
    @kotlinx.serialization.Transient val automaticTarget: Boolean = false,
) {
    fun valid() = activity in hollybike.api.types.event.activities &&
        (activity != "moto" || (variant == null && trailPercent == null && technical == null && kph == null)) &&
        (variant == null || variant in setOf("direct", "cycleways", "flat")) &&
        (trailPercent == null || trailPercent in 0..100) &&
        (technical == null || technical in hollybike.api.types.event.levels) &&
        (kph == null || kph in 3.0..60.0) &&
        profile in setOf("fast", "winding", "scenic") && start.validPoint() && end.validPoint() &&
        avoid.size <= 8 && avoid.all { it.validPoint() } &&
        calculateDistance(listOf(start, end)) in 20.0..150000.0
}

@Serializable
internal data class RoadJunction(val index: Int, val road: String, val roundabout: Boolean)

@Serializable
internal data class RoadLeg(
    val shape: List<List<Double>>,
    val meters: Int,
    val seconds: Int,
    val alternatives: Int,
    val relief: Boolean,
    val junctions: List<RoadJunction> = emptyList(),
    val cycle: CycleLeg? = null,
)

internal data class Candidate(
    val shape: List<List<Double>>,
    val meters: Double,
    val seconds: Double,
    val ruralShare: Double,
    val junctions: List<RoadJunction> = emptyList(),
) {
    // Sample at road scale. Summing every tiny bearing change rewards noisy
    // geometries. Cap sharp changes so a single interchange cannot win.
    fun bendsPerKm(): Double {
        var anchor = shape.first()
        var previous: Double? = null
        var bends = 0.0
        for (point in shape) {
            val x = (point[0] - anchor[0]) * cos(Math.toRadians(point[1]))
            val y = point[1] - anchor[1]
            if (hypot(x, y) * 111195 < 90) continue
            val bearing = atan2(y, x)
            previous?.let {
                val angle = abs(atan2(sin(bearing - it), cos(bearing - it)))
                bends += (angle - 0.12).coerceIn(0.0, 1.15)
            }
            previous = bearing
            anchor = point
        }
        return bends / max(1.0, meters / 1000)
    }
}

// Check the segments, not just vertices. IGN can route straight through a
// restriction between two otherwise distant points on a sparsely sampled road.
internal fun Candidate.clears(point: List<Double>): Boolean {
    val scale = 111195 * cos(Math.toRadians(point[1]))
    var x = (shape.first()[0] - point[0]) * scale
    var y = (shape.first()[1] - point[1]) * 111195
    for (i in 1 until shape.size) {
        val nextX = (shape[i][0] - point[0]) * scale
        val nextY = (shape[i][1] - point[1]) * 111195
        val dx = nextX - x
        val dy = nextY - y
        val length2 = dx * dx + dy * dy
        val t = if (length2 == 0.0) 0.0 else (-(x * dx + y * dy) / length2).coerceIn(0.0, 1.0)
        if (hypot(x + t * dx, y + t * dy) <= 200) return false
        x = nextX
        y = nextY
    }
    return true
}

internal enum class Variant { Direct, Short, Secondary }

internal class RoadbookPlanner(
    private val request: suspend (LegRequest, Variant) -> Candidate?,
    private val heights: suspend (List<List<Double>>) -> List<Double>?,
    private val cycling: suspend (LegRequest) -> RoadLeg? = { throw CycleUnavailable() },
) {
    suspend fun plan(input: LegRequest): RoadLeg? = coroutineScope {
        require(input.valid())
        if (input.activity != "moto") return@coroutineScope cycling(input)
        val variants = if (input.profile == "fast" && !input.avoidTolls && input.avoid.isEmpty()) listOf(Variant.Direct)
            else Variant.entries
        var failed = false
        val paths = variants.map { v ->
            async { runCatching { request(input, v) } }
        }.awaitAll().mapNotNull { result ->
            currentCoroutineContext().ensureActive()
            if (result.isFailure) failed = true
            result.getOrNull()
        }.distinctBy { it.shape }.filter { path -> input.avoid.all(path::clears) }
        val best = paths.minOfOrNull { it.seconds }
        if (best == null) {
            check(!failed)
            return@coroutineScope null
        }
        // Keep leisure variants bounded, even if the provider returns a very large loop.
        val choices = paths.filter { it.seconds <= best * 1.65 + 180 }
        val samples = 18
        val elevations = if (input.profile == "scenic" && choices.size > 1) {
            val points = choices.flatMap { route ->
                List(samples) { i -> route.shape[i * route.shape.lastIndex / (samples - 1)] }
            }
            try {
                heights(points)?.takeIf { it.size == points.size && it.all { z -> z in -450.0..6000.0 } }
                    ?.chunked(samples)
            } catch (_: Exception) {
                currentCoroutineContext().ensureActive()
                null
            }
        } else null
        val index = choices.indices.maxBy { i ->
            val route = choices[i]
            val penalty = (route.seconds - best) / best
            when (input.profile) {
                "winding" -> route.bendsPerKm() * (0.25 + 0.75 * route.ruralShare) - penalty
                "scenic" -> {
                    val relief = elevations?.get(i)?.let { (it.max() - it.min()) / 450.0 } ?: 0.0
                    route.ruralShare + min(1.5, relief) - penalty * .55
                }
                else -> -penalty
            }
        }
        val chosen = choices[index]
        RoadLeg(chosen.shape, chosen.meters.roundToInt(), chosen.seconds.roundToInt(), choices.size, elevations != null, chosen.junctions)
    }
}
