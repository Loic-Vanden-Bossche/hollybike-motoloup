package hollybike.api.services.rider

import hollybike.api.types.event.activities
import kotlinx.serialization.json.*

// Only ever returned to the owner. Extra fields allow the Android profile to
// evolve independently. Zero means "no motorcycle", null is legacy automatic assignment.
internal fun validateActivity(activity: String, bike: Int?, cycle: JsonObject?) {
    require(activity in activities && (bike == null || bike >= 0))
    if (activity == "moto") {
        require(cycle == null)
        return
    }
    require(bike == 0)
    if (cycle == null) return
    require(cycle.toString().encodeToByteArray().size <= 16384)
    cycle["activity"]?.let { require(it.jsonPrimitive.content == activity) }
    cycle["walking"]?.let { segments ->
        var previous = 0L
        for (entry in segments.jsonArray) {
            val range = entry.jsonArray
            require(range.size == 3)
            val first = requireNotNull(range[0].jsonPrimitive.longOrNull)
            val last = requireNotNull(range[1].jsonPrimitive.longOrNull)
            require(first >= previous && last > first && range[2].jsonPrimitive.content in setOf("walk", "carry", "pedal"))
            previous = last
        }
    }
}
