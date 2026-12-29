package hollybike.api.services.season

import hollybike.api.services.rider.*
import hollybike.api.services.workshop.WorkshopTrack
import hollybike.api.services.workshop.speedFor
import hollybike.api.types.journey.Feature
import hollybike.api.types.journey.calculateDistance
import kotlinx.serialization.json.*
import java.time.Instant
import kotlin.math.max
import kotlin.math.roundToInt

internal fun PersonalRide.trace(): List<SeasonSample> {
    val pauses = breaks.toSet()
    val origin = fixes.first().first()
    var total = 0.0
    var previous: List<Double>? = null
    return buildList {
        for ((i, p) in fixes.withIndex()) {
            val point = listOf(p[1] / 1e5, p[2] / 1e5)
            val elapsed = ((p[0] - origin) / 1000).toInt()
            if (i in pauses) add(SeasonSample(elapsed))
            else previous?.let { total += calculateDistance(listOf(it, point)) }
            previous = point
            add(SeasonSample(elapsed, total.roundToInt(), point[0], point[1],
                p[3] / 10.0, speed = p[5].takeIf { it >= 0 }?.times(.036)))
        }
    }
}

private fun WorkshopTrack.trace(course: Boolean, activity: String): List<SeasonSample> {
    val properties = (source as? Feature)?.properties
    val times = properties?.get("coordTimes") as? JsonArray
    val speeds = properties?.get("speed") as? JsonArray
    fun time(i: Int) = (times?.getOrNull(i) as? JsonPrimitive)?.contentOrNull?.let {
        runCatching { Instant.parse(it).toEpochMilli() }.getOrNull()
    }
    val start = time(0)
    var distance = 0.0
    var index = 0
    val kph = speedFor(activity)
    return buildList {
        for (line in lines) for ((i, point) in line.withIndex()) {
            if (i > 0) distance += calculateDistance(listOf(line[i - 1], point))
            val at = time(index)
            val speed = (speeds?.getOrNull(index) as? JsonPrimitive)?.doubleOrNull
            index++
            val elapsed = when {
                course -> (distance * 3.6 / kph).roundToInt()
                at != null && start != null && at >= start -> ((at - start) / 1000).toInt()
                else -> continue // Never invent a time for an older GPS trace.
            }
            if (i == 0 && isNotEmpty()) add(SeasonSample(elapsed))
            add(SeasonSample(elapsed, distance.roundToInt(), point[0], point[1], point.getOrNull(2), speed = speed?.times(3.6)))
        }
    }
}

private fun List<SeasonSample>.bounded(limit: Int): List<SeasonSample> {
    if (size <= limit) return this
    var previous = 0
    return List(limit) { i ->
        val index = (i.toLong() * lastIndex / (limit - 1)).toInt()
        // Preserve breaks even if the corresponding fixes fall between sampled points.
        val gap = (previous + 1 until index).any { this[it].lon == null }
        previous = index
        if (gap) this[index].copy(lon = null, lat = null) else this[index]
    }
}

internal suspend fun RiderStore.sportRecord(owner: Int, key: String, load: suspend (String) -> ByteArray?): RecordDetail {
    val (record, path, samples) = account(owner) {
        val record = season(owner).second.records(phoneLogs(owner)).find { it.key == key } ?: throw PersonalRideMissing()
        val path = if (key.startsWith("j:")) {
            prepareStatement("""SELECT journey FROM users_journeys WHERE "user"=? AND id_user_journey=?""").use {
                it.setInt(1, owner)
                it.setInt(2, key.substringAfter(':').toInt())
                it.executeQuery().use { r -> if (r.next()) r.getString(1) else null }
            }
        } else null
        Triple(record, path, if (record.source == "phone") null else sportSamples(owner, key))
    }
    val detail = when {
        samples != null -> samples
        key.startsWith("p:") -> personal(owner, key.substringAfter(':').toLong()).ride?.trace().orEmpty()
        path != null -> load(path)?.let { WorkshopTrack.read(it).trace(false, record.activity) }.orEmpty()
        else -> emptyList()
    }
    return RecordDetail(record, detail.bounded(30000))
}

internal suspend fun RiderStore.fitCourse(owner: Int, journey: Int, load: suspend (String) -> ByteArray?): FitActivity {
    val (title, path) = account(owner) {
        prepareStatement("""
            SELECT j.name,j.file FROM journeys j JOIN users u ON u.association=j.association
            WHERE u.id_user=? AND j.id_journey=? AND j.file IS NOT NULL
        """).use {
            it.setInt(1, owner)
            it.setInt(2, journey)
            it.executeQuery().use { r ->
                if (!r.next()) throw PersonalRideMissing()
                r.getString(1) to r.getString(2)
            }
        }
    }
    val track = WorkshopTrack.read(load(path) ?: throw PersonalRideMissing())
    // A disconnected track must not turn into a single, falsely navigable line.
    require(track.lines.size == 1 && track.meters > 0)
    val activity = track.activity ?: "road"
    val samples = track.trace(true, activity).bounded(30000)
    return FitActivity(System.currentTimeMillis(), max(samples.last().seconds, 1), track.meters, activity, title, samples)
}

internal fun RecordDetail.fit(): FitActivity {
    require(record.activity == "moto" || record.activity.cycle())
    val duration = max(record.seconds ?: 0, samples.lastOrNull()?.seconds ?: 0)
    require(duration in 1..604800)
    return FitActivity(record.start, duration, record.meters, record.activity, record.device ?: "HollyBike",
        samples, record.indoor)
}
