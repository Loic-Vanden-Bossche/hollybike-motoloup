package hollybike.api.services.roadbook

import hollybike.api.services.fuel.validPoint
import hollybike.api.services.notifications.ForecastPoint
import hollybike.api.services.notifications.RideForecast
import hollybike.api.types.journey.calculateDistance
import kotlinx.coroutines.*
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import okhttp3.OkHttpClient
import okhttp3.Request
import java.util.concurrent.TimeUnit
import kotlin.math.*

@Serializable
internal data class TimedStop(val meters: Int, val pause: Int)

@Serializable
internal data class SlotRoute(
    val name: String, val shape: List<List<Double>>, val seconds: Int,
    val pause: Int = 0, val stops: List<TimedStop> = emptyList(),
) {
    fun valid() = name.length <= 160 && shape.size in 2..30000 && shape.all { it.validPoint() } &&
        seconds in 1..604800 && pause in 0..1440 && stops.size <= 120 &&
        stops.all { it.meters in 0..5000000 && it.pause in 0..1440 } && stops.sumOf { it.pause } <= pause
}

@Serializable
internal data class SlotRequest(val routes: List<SlotRoute>, val departures: List<Long>) {
    fun valid() = routes.size in 1..3 && routes.all { it.valid() } &&
        departures.size in 1..4 && departures.all { it in 0..4102444799999L }
}

@Serializable
internal data class WeatherSample(
    val at: Long, val point: List<Double>, val meters: Int, val wind: Double? = null,
    val gust: Double? = null, val rain: Double? = null, val exposed: Boolean? = null,
)

@Serializable
internal data class SimulatedSlot(
    val route: Int, val departure: Long, val arrival: Long, val samples: List<WeatherSample>,
)

@Serializable
internal data class SlotResults(val checked: Long, val slots: List<SimulatedSlot>)

internal data class Passage(val point: List<Double>, val meters: Int, val delay: Long, val heading: Double) {
    val grid = requireNotNull(ForecastPoint.from(point[1], point[0]))
}

// Sample in distance order, not vertex order. Pauses without an assigned stop
// are spread across the ride. A known stop delays only subsequent passages.
internal fun SlotRoute.passages(): List<Passage> {
    val spans = shape.zipWithNext { a, b -> calculateDistance(listOf(a, b)) }
    val total = spans.sum()
    require(total.isFinite() && total >= 1)
    val freePause = pause - stops.sumOf { it.pause }
    var cursor = 0
    var before = 0.0
    return (0..4).map { i ->
        val fraction = i / 4.0
        val distance = total * fraction
        while (cursor < spans.lastIndex && (spans[cursor] < .01 || before + spans[cursor] < distance)) {
            before += spans[cursor++]
        }
        val a = shape[cursor]
        val b = shape[cursor + 1]
        val ratio = if (spans[cursor] > 0) ((distance - before) / spans[cursor]).coerceIn(0.0, 1.0) else 1.0
        val point = List(2) { axis -> a[axis] + (b[axis] - a[axis]) * ratio }
        val heading = atan2((b[0] - a[0]) * cos(Math.toRadians(point[1])), b[1] - a[1])
        val paused = stops.filter { it.meters < distance || i == 4 }.sumOf { it.pause }
        val delay = ((seconds + freePause * 60) * 1000L * fraction).roundToLong() + paused * 60000L
        Passage(point, distance.roundToInt(), delay, heading)
    }
}

internal fun Passage.sample(departure: Long, hours: JsonObject?): WeatherSample {
    val at = departure + delay
    val current = at / 3600000 * 3600
    fun index(key: Long) = (hours?.get("time") as? JsonArray)
        ?.indexOfFirst { (it as? JsonPrimitive)?.longOrNull == key } ?: -1
    fun read(name: String, index: Int, limit: Int) = ((hours?.get(name) as? JsonArray)?.getOrNull(index) as? JsonPrimitive)
        ?.doubleOrNull?.takeIf { it >= 0 && it <= limit }
    val i = index(current)
    val next = index(current + 3600)
    val direction = read("wind_direction_10m", i, 360)
    val speed = read("wind_speed_10m", i, 450)
    val angle = direction?.let { Math.toRadians(it) - heading }
    val wind = if (angle != null && speed != null) speed * cos(angle) else null
    val gust = read("wind_gusts_10m", next, 500)
    val exposed = when {
        gust != null && gust >= 50 -> true
        angle != null && speed != null && abs(speed * sin(angle)) >= 25 -> true
        gust != null && wind != null -> false
        else -> null
    }
    return WeatherSample(at, point, meters, wind, gust, read("precipitation", next, 1000), exposed)
}

internal object PassageForecast {
    private val http by lazy {
        OkHttpClient.Builder().followRedirects(false).callTimeout(6, TimeUnit.SECONDS).build()
    }

    suspend fun fetch(points: List<ForecastPoint>): Map<ForecastPoint, JsonObject> = withContext(Dispatchers.IO) {
        try {
            // Open-Meteo receives rounded waypoints, never the rider, route or timetable.
            val url = "https://api.open-meteo.com/v1/forecast?latitude=" + points.joinToString(",") { it.lat } +
                "&longitude=" + points.joinToString(",") { it.lon } +
                "&hourly=wind_direction_10m,wind_speed_10m,wind_gusts_10m,precipitation" +
                "&wind_speed_unit=kmh&precipitation_unit=mm&timezone=UTC&timeformat=unixtime&forecast_days=8"
            val request = Request.Builder().url(url).header("User-Agent", "HollyBike/route-slots").build()
            http.newCall(request).execute().use { reply ->
                if (!reply.isSuccessful) return@use emptyMap()
                val body = reply.body.byteStream().readNBytes(500001)
                if (body.size > 500000) return@use emptyMap()
                RideForecast.decode(points, body.decodeToString())
            }
        } catch (_: Exception) {
            currentCoroutineContext().ensureActive()
            emptyMap()
        }
    }
}

internal suspend fun compareSlots(
    input: SlotRequest,
    forecast: suspend (List<ForecastPoint>) -> Map<ForecastPoint, JsonObject> = PassageForecast::fetch,
): SlotResults {
    require(input.valid())
    val routes = input.routes.map { it.passages() }
    val data = forecast(routes.flatten().map { it.grid }.distinct())
    return SlotResults(System.currentTimeMillis(), routes.flatMapIndexed { index, passages ->
        input.departures.map { time ->
            SimulatedSlot(index, time, time + passages.last().delay, passages.map { it.sample(time, data[it.grid]) })
        }
    })
}
