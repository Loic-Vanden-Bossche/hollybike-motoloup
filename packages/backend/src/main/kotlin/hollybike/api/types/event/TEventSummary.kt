package hollybike.api.types.event

import kotlinx.serialization.Serializable

/** Distances and elevation in metres, cumulative rider time in seconds, money in cents. */
@Serializable
data class TEventSummary(
	val participants: Int,
	val completedRiders: Int,
	val openRecordings: Int,
	val steps: Int,
	val plannedMeters: Long?,
	val elevationGainMeters: Double?,
	val recordedMeters: Double?,
	val recordedSeconds: Long?,
	val photos: Long,
	val finances: TEventFinances?
)

@Serializable
data class TEventFinances(val budget: Int?, val spent: Long)
