package hollybike.api.services.group

import kotlinx.serialization.Serializable
import kotlin.math.abs

internal const val MAX_PLAN_BYTES = 6 * 1024 * 1024
internal const val MAX_ROUTE_METERS = 10_000_000
internal const val MAX_ROUTE_SECONDS = 2_592_000

@Serializable
internal data class PlanStop(
    val name: String, val kind: String = "via", val meters: Double,
    val pause: Int, val arrival: Int, val departure: Int,
)

@Serializable
internal data class PlanMark(val at: Double, val road: String, val circle: Boolean)

@Serializable
internal data class PlanNavigation(val avoidTolls: Boolean, val avoidHighways: Boolean, val marks: List<PlanMark>)

@Serializable
internal data class PlanTrack(
    val points: List<List<Double>>, val schedule: List<PlanStop>, val navigation: PlanNavigation? = null,
    @OptIn(kotlinx.serialization.ExperimentalSerializationApi::class)
    @kotlinx.serialization.EncodeDefault val activity: String = "moto",
) {
    fun validate() {
        require(activity in hollybike.api.types.event.activities)
        require(points.size in 2..30_000)
        for ((i, point) in points.withIndex()) {
            require(point.size == 3 && point[0] in -180.0..180.0 && point[1] in -85.0..85.0)
            require(point[2] in 0.0..MAX_ROUTE_METERS.toDouble())
            if (i == 0) require(point[2] == 0.0) else {
                val last = points[i - 1]
                require(point[2] > last[2] && (point[0] != last[0] || point[1] != last[1]))
            }
        }
        val length = points.last()[2]
        if (schedule.isNotEmpty()) {
            require(schedule.size in 2..32)
            require(schedule.first().meters == 0.0 && schedule.first().arrival == 0)
            require(abs(schedule.last().meters - length) <= 1.0)
            for ((i, stop) in schedule.withIndex()) {
                require(stop.name.length <= 80 && stop.name.none(Char::isISOControl))
                require(stop.kind in setOf("pause", "food", "fuel", "view", "via", "pump", "water", "shelter", "charging", "workshop", "parking"))
                require(stop.meters in 0.0..length + 1.0 && stop.pause in 0..360)
                require(stop.arrival in 0..MAX_ROUTE_SECONDS && stop.departure in 0..MAX_ROUTE_SECONDS)
                require(stop.departure == stop.arrival + stop.pause * 60)
                if (i > 0) {
                    val previous = schedule[i - 1]
                    require(stop.meters > previous.meters && stop.arrival >= previous.departure)
                }
            }
        }
        val marks = navigation?.marks ?: return
        require(marks.size <= 30_000)
        var at = 0.0
        for (mark in marks) {
            require(mark.road.length <= 80 && mark.road.none(Char::isISOControl))
            require(mark.at in at..length + 1.0)
            at = mark.at
        }
    }
}
