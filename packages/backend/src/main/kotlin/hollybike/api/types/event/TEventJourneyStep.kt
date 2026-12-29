/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.types.event

import hollybike.api.repository.EventJourneyStep
import hollybike.api.types.journey.TJourneyPartial
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
data class TEventJourneyStep(
	val id: Int,
	@SerialName("journey_id")
	val journeyId: Int,
	val name: String?,
	val position: Int,
	@SerialName("is_current")
	val isCurrent: Boolean,
	val journey: TJourneyPartial,
	val pauses: List<Int>? = null,
	val activity: String = "moto",
	val difficulty: Difficulty? = null,
	@SerialName("workshop_version") val workshopVersion: Int = 1,
) {
	constructor(entity: EventJourneyStep) : this(
		id = entity.id.value,
		journeyId = entity.journey.id.value,
		name = entity.name,
		position = entity.position,
		isCurrent = entity.isCurrent,
		journey = TJourneyPartial(entity.journey),
		activity = entity.activity,
		workshopVersion = entity.workshopVersion,
		difficulty = entity.difficulty?.let { kotlinx.serialization.json.Json.decodeFromString<Difficulty>(it) },
		pauses = entity.pauseMinutes?.split(",")?.map(String::toInt),
	)
}

@Serializable
data class TEventJourneyStepsState(
	@SerialName("journey_steps")
	val journeySteps: List<TEventJourneyStep>,
	@SerialName("current_step_id")
	val currentStepId: Int?,
	@SerialName("current_journey")
	val currentJourney: TJourneyPartial?,
) {
	constructor(steps: List<EventJourneyStep>) : this(
		journeySteps = steps.map { TEventJourneyStep(it) },
		currentStepId = steps.firstOrNull { it.isCurrent }?.id?.value,
		currentJourney = steps.firstOrNull { it.isCurrent }?.journey?.let { TJourneyPartial(it) },
	)
}
