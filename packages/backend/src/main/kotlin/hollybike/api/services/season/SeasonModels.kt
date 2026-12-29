package hollybike.api.services.season

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonElement

/** Private distances use metres, elapsed times use seconds and instants are UTC epoch milliseconds. */
@Serializable
internal data class SeasonSample(
    val seconds: Int, val meters: Int? = null, val lon: Double? = null, val lat: Double? = null,
    val altitude: Double? = null, val cadence: Int? = null, val speed: Double? = null,
    val power: Int? = null, val heart: Int? = null,
)

@Serializable
internal data class FitActivity(
    val start: Long, val seconds: Int, val meters: Int?, val activity: String, val device: String?,
    val samples: List<SeasonSample>, val indoor: Boolean = false,
)

@Serializable internal data class Goal(val name: String, val date: Long, val days: List<Int>)
@Serializable internal data class Block(val name: String, val unit: String, val target: Int, val repeat: Int = 1)
@Serializable internal data class Outing(val id: Int, val name: String, val start: Long, val activity: String)
@Serializable
internal data class Lap(
    val block: Int, val repeat: Int, val state: String, val seconds: Int, val meters: Int? = null,
)

@Serializable
internal data class SessionResult(
    val start: Long, val seconds: Int, val meters: Int? = null, val indoor: Boolean,
    val declared: Boolean = false, val bike: String? = null, val electric: Boolean = false, val load: Double = 0.0,
    val laps: List<Lap>, val samples: List<SeasonSample> = emptyList(),
)

@Serializable
internal data class TrainingSession(
    val id: Int = 0, val name: String, val activity: String, val start: Long, val kind: String,
    val target: Int? = null, val event: Int? = null, val blocks: List<Block>,
    val result: SessionResult? = null, val feeling: String? = null,
)

@Serializable
internal data class SeasonBike(
    val key: String, val name: String, val activity: String, val electric: Boolean,
    val estimate: Double? = null, val capacity: Double? = null,
)

@Serializable
internal data class SportRecord(
    val key: String, val name: String, val activity: String, val start: Long, val seconds: Int?, val meters: Int?,
    val indoor: Boolean = false, val declared: Boolean = false, val bike: String? = null, val electric: Boolean = false,
    val load: Double = 0.0, val device: String? = null, val source: String = "phone",
    val session: Int? = null, val selected: Boolean = true,
)

@Serializable internal data class Placement(val bike: String, val at: Long)
@Serializable internal data class Service(val at: Long, val text: String, val cost: Int?, val invoice: String?)

@Serializable
internal data class Component(
    val id: Int, val name: String, val kind: String, val bike: String, val since: Long,
    val limitMeters: Int?, val limitHours: Int?, val meters: Long = 0, val seconds: Long = 0,
    val retired: Boolean = false, val moves: List<Placement>, val services: List<Service> = emptyList(),
    val until: Long? = null,
)

@Serializable
internal data class Reading(
    val id: Int = 0, val bike: String, val at: Long, val odometer: Double, val cost: Int,
    val amount: Double? = null, val full: Boolean = false, val before: Int? = null,
    val after: Int? = null, val forecast: Double? = null,
)

@Serializable internal data class TripCost(val key: String, val cost: Int)
@Serializable
internal data class Consumption(
    val bike: String, val spent: Long, val rate: Double? = null, val range: Double? = null,
    val delta: Double? = null, val distance: Double? = null, val count: Int = 0,
    val trips: List<TripCost> = emptyList(),
)

@Serializable internal data class Imported(val digest: String, val record: SportRecord, val replaces: String?)
@Serializable
internal data class SeasonPlan(
    val next: Int = 1, val goal: Goal? = null, val sessions: List<TrainingSession> = emptyList(),
    val bikes: List<SeasonBike> = emptyList(), val components: List<Component> = emptyList(),
    val readings: List<Reading> = emptyList(), val imports: List<Imported> = emptyList(),
)

@Serializable
internal data class SeasonView(
    val revision: Int, val owner: Int, val goal: Goal?, val sessions: List<TrainingSession>, val outings: List<Outing>,
    val records: List<SportRecord>, val bikes: List<SeasonBike>, val components: List<Component>,
    val readings: List<Reading>, val consumptions: List<Consumption>,
)

@Serializable
internal data class SeasonChange(
    val action: String, val revision: Int? = null, val id: Int? = null, val goal: Goal? = null,
    val session: TrainingSession? = null, val sessions: List<TrainingSession>? = null,
    val result: SessionResult? = null, val feeling: String? = null, val bike: JsonElement? = null,
    val name: String? = null, val kind: String? = null, val at: Long? = null,
    val limitMeters: Int? = null, val limitHours: Int? = null, val from: String? = null, val text: String? = null,
    val cost: Int? = null, val invoice: String? = null, val reading: Reading? = null,
)

@Serializable internal data class RecordDetail(val record: SportRecord, val samples: List<SeasonSample>)
@Serializable
internal data class FitPreview(
    val record: SportRecord, val matches: List<SportRecord>, val samples: List<SeasonSample>, val duplicate: Boolean,
)
