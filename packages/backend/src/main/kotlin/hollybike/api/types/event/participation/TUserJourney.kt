/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.types.event.participation

import hollybike.api.repository.UserJourney
import kotlin.time.Instant
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
data class TUserJourney(
	val id: Int,
	val file: String,
	val name: String? = null,
	@SerialName("avg_speed")
	val avgSpeed: Double? = null,
	@SerialName("total_elevation_loss")
	val totalElevationLoss: Double? = null,
	@SerialName("total_elevation_gain")
	val totalElevationGain: Double? = null,
	@SerialName("total_distance")
	val totalDistance: Double? = null,
	@SerialName("min_elevation")
	val minElevation: Double? = null,
	@SerialName("max_elevation")
	val maxElevation: Double? = null,
	@SerialName("avg_g_force")
	val avgGForce: Double? = null,
	@SerialName("max_g_force")
	val maxGForce: Double? = null,
	@SerialName("total_time")
	val totalTime: Long? = null,
	@SerialName("max_speed")
	val maxSpeed: Double? = null,
	@SerialName("created_at")
	val createdAt: Instant,
	@SerialName("event_name")
	val eventName: String? = null,
	@SerialName("step_name")
	val stepName: String? = null,
	@SerialName("is_better_than")
	val isBetterThan: Map<String, Double>? = null,
	@SerialName("event_id")
	val eventId: Int? = null,
	@SerialName("step_id")
	val stepId: Int? = null
) {
	constructor(
		journey: UserJourney,
		isBetterThan: Map<String, Double>?,
		eventName: String? = null,
		stepName: String? = null,
		eventId: Int? = null,
		stepId: Int? = null
	): this (
		journey.id.value,
		journey.journeySigned,
		journey.name,
		journey.avgSpeed,
		journey.totalElevationLoss,
		journey.totalElevationGain,
		journey.totalDistance,
		journey.minElevation,
		journey.maxElevation,
		journey.avgGForce,
		journey.maxGForce,
		journey.totalTime,
		journey.maxSpeed,
		journey.createdAt,
		eventName,
		stepName,
		isBetterThan,
		eventId,
		stepId
	)
}


