/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.services

import hollybike.api.exceptions.BadRequestException
import hollybike.api.exceptions.EventJourneyStepNotFoundException
import hollybike.api.json
import hollybike.api.repository.*
import hollybike.api.services.storage.StorageService
import hollybike.api.services.rider.attachRiderBike
import hollybike.api.types.event.participation.TEventCallerParticipationStepJourney
import hollybike.api.types.event.participation.TUserJourney
import hollybike.api.types.journey.*
import hollybike.api.types.user.EUserScope
import hollybike.api.types.user.EUserStatus
import hollybike.api.types.association.EAssociationsStatus
import java.util.UUID
import hollybike.api.types.websocket.*
import hollybike.api.utils.AccelPreprocess
import hollybike.api.utils.EkfPositionSample
import hollybike.api.utils.EkfJourney
import hollybike.api.utils.EkfState
import hollybike.api.utils.PositionSample
import hollybike.api.utils.search.SearchParam
import hollybike.api.utils.search.applyParam
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import org.jetbrains.exposed.v1.core.*
import org.jetbrains.exposed.v1.dao.load
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.deleteWhere
import org.jetbrains.exposed.v1.jdbc.selectAll
import org.jetbrains.exposed.v1.jdbc.select
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt
import kotlin.time.Instant

class UserEventPositionService(
	private val db: Database,
	private val scope: CoroutineScope,
	private val storageService: StorageService
) {
	data class Broadcast(val message: Body, val participants: Set<Int>)

	// One membership query for a broadcast, regardless of the number of listeners.
	fun participants(eventId: Int): Set<Int> = transaction(db) {
		EventParticipations.innerJoin(Events)
			.innerJoin(Users, { EventParticipations.user }, { Users.id })
			.innerJoin(Associations, { Events.association }, { Associations.id })
			.select(EventParticipations.user).where {
				(EventParticipations.event eq eventId) and (EventParticipations.isJoined eq true) and
					(Users.association eq Events.association) and (Users.status eq EUserStatus.Enabled.value) and
					(Associations.status eq EAssociationsStatus.Enabled.value)
			}.mapTo(mutableSetOf()) { it[EventParticipations.user].value }
	}

	private val receiveChannels: MutableMap<Pair<Int, Int>, Channel<Body>> = mutableMapOf()

	private val sendChannels: MutableMap<Int, MutableSharedFlow<Broadcast>> = mutableMapOf()

	val lastPosition = ConcurrentHashMap<Int, ConcurrentHashMap<Int, UserEventPosition>>()

	@Synchronized
	fun getSendChannel(eventId: Int): MutableSharedFlow<Broadcast> {
		return sendChannels[eventId] ?: run {
			MutableSharedFlow<Broadcast>(extraBufferCapacity = 15).apply { sendChannels[eventId] = this }
		}
	}

	private suspend fun sendPosition(eventId: Int, position: UserEventPosition) {
		val members = participants(eventId)
		if (position.user.id.value in members) {
			getSendChannel(eventId).emit(Broadcast(UserReceivePosition(position), members))
		}
	}

	private suspend fun sendStopPosition(eventId: Int, user: Int) {
		if (lastPosition[eventId]?.remove(user) != null) {
			getSendChannel(eventId).emit(Broadcast(StopUserReceivePosition(user), participants(eventId)))
		}
	}

	@Synchronized
	fun getReceiveChannel(eventId: Int, userId: Int): Channel<Body> {
		return receiveChannels[eventId to userId] ?: run {
			lastPosition.computeIfAbsent(eventId) { ConcurrentHashMap() }
			Channel<Body>(Channel.BUFFERED).apply {
				scope.launch {
					listenChannel(eventId, userId)
				}
				receiveChannels[eventId to userId] = this
			}
		}
	}

	private suspend fun Channel<Body>.listenChannel(eventId: Int, userId: Int) {
		val event = transaction(db) { Event.findById(eventId) } ?: return
		val user = transaction(db) { User.findById(userId) } ?: return
		val participation = transaction(db) {
			EventParticipation.find {
				(EventParticipations.user eq user.id) and (EventParticipations.event eq event.id) and (EventParticipations.isJoined eq true)
			}.firstOrNull()
		} ?: return
		for (message in this) {
			if(message is UserSendPosition) {
				val entity = transaction(db) {
					val currentStep = when (val pinned = message.recordedStep) {
						null -> getCurrentEventStep(eventId)
						0 -> null
						else -> getStepForEvent(eventId, pinned) ?: return@transaction null
					}
					UserEventPosition.new {
						this.user = user
						this.event = event
						this.participation = participation
						this.journeyStep = currentStep
						this.latitude = message.latitude
						this.longitude = message.longitude
						this.altitude = message.altitude
						this.time = message.time
						this.speed = message.speed
						this.heading = message.heading
						this.accelerationX = message.accelerationX
						this.accelerationY = message.accelerationY
						this.accelerationZ = message.accelerationZ
						this.accuracy = message.accuracy
						this.speedAccuracy = message.speedAccuracy
					}.load(UserEventPosition::user)
				} ?: continue
				lastPosition[eventId]!![userId] = entity
				sendPosition(eventId, entity)
			} else if(message is StopUserSendPosition) {
				sendStopPosition(eventId, userId)
			}
		}
	}

	private fun authorizeGet(caller: User, target: UserJourney): Boolean = when(caller.scope) {
		EUserScope.User -> target.user?.id == caller.id
		EUserScope.Admin -> target.user?.association?.id == caller.association.id
		EUserScope.Root -> true
	}

	private infix fun UserJourney?.getIfAllowed(caller: User): UserJourney? = this?.let { if(authorizeGet(caller, it)) it else null }

	private fun getCurrentEventStep(eventId: Int): EventJourneyStep? {
		return EventJourneyStep.find {
			(EventJourneySteps.event eq eventId) and (EventJourneySteps.isCurrent eq true)
		}.limit(1).firstOrNull()
	}

	private fun getStepForEvent(eventId: Int, stepId: Int): EventJourneyStep? {
		return EventJourneyStep.find {
			(EventJourneySteps.id eq stepId) and (EventJourneySteps.event eq eventId)
		}.limit(1).firstOrNull()
	}

	private fun getParticipation(user: User, event: Event): EventParticipation? {
		return EventParticipation.find {
			(EventParticipations.user eq user.id) and (EventParticipations.event eq event.id)
		}.firstOrNull()
	}

	fun getUserJourneyFromEvent(user: User, event: Event): UserJourney? = transaction(db) {
		val currentStep = getCurrentEventStep(event.id.value)
		if (currentStep == null) {
			val participation = getParticipation(user, event) ?: return@transaction null
			return@transaction participation.load(EventParticipation::journey).journey
		}
		getUserJourneyFromEventStep(user, event, currentStep.id.value)
	}

	fun getUserJourneyFromEventStep(user: User, event: Event, stepId: Int): UserJourney? = transaction(db) {
		if (getStepForEvent(event.id.value, stepId) == null) {
			return@transaction null
		}
		val participation = getParticipation(user, event) ?: return@transaction null
		val stepJourney = EventParticipationStepJourney.find {
			(EventParticipationStepJourneys.participation eq participation.id) and
				(EventParticipationStepJourneys.step eq stepId)
		}.limit(1).firstOrNull()

		stepJourney?.journey ?: if (getCurrentEventStep(event.id.value)?.id?.value == stepId) {
			participation.load(EventParticipation::journey).journey
		} else {
			null
		}
	}

	fun removeUserJourneyFromEvent(user: User, event: Event) = transaction(db) {
		val currentStep = getCurrentEventStep(event.id.value)
		if (currentStep == null) {
			val participation = getParticipation(user, event) ?: return@transaction
			participation.journey?.let { clearJourneyContextLink(it) }
			participation.journey = null
			return@transaction
		}
		removeUserJourneyFromEventStep(user, event, currentStep.id.value)
	}

	fun removeUserJourneyFromEventStep(user: User, event: Event, stepId: Int) = transaction(db) {
		if (getStepForEvent(event.id.value, stepId) == null) {
			throw EventJourneyStepNotFoundException("Étape $stepId introuvable")
		}
		val participation = getParticipation(user, event) ?: return@transaction

		val stepMappings = EventParticipationStepJourney.find {
			(EventParticipationStepJourneys.participation eq participation.id) and
				(EventParticipationStepJourneys.step eq stepId)
		}.toList()
		stepMappings.forEach { mapping ->
			clearJourneyContextLink(mapping.journey)
			mapping.delete()
		}

		UsersEventsPositions.deleteWhere {
			(UsersEventsPositions.participation eq participation.id) and
				(UsersEventsPositions.journeyStep eq stepId)
		}

		if (getCurrentEventStep(event.id.value)?.id?.value == stepId) {
			participation.journey?.let { clearJourneyContextLink(it) }
			participation.journey = null
		}
	}

	private fun clearJourneyContextLink(userJourney: UserJourney) {
		userJourney.event = null
		userJourney.eventJourneyStep = null
	}

	fun getCallerStepJourneys(
		user: User,
		event: Event,
		steps: List<EventJourneyStep>
	): List<TEventCallerParticipationStepJourney> = transaction(db) {
		val participation = getParticipation(user, event) ?: return@transaction emptyList()
		val mappings = EventParticipationStepJourney.find {
			EventParticipationStepJourneys.participation eq participation.id
		}.associateBy { it.step.id.value }
		val recordedCounts = UserEventPosition.find {
			UsersEventsPositions.participation eq participation.id
		}.groupingBy { it.journeyStep?.id?.value }.eachCount()

		steps.sortedBy { it.position }.map { step ->
			val mapping = mappings[step.id.value]
			val journey = mapping?.journey
			TEventCallerParticipationStepJourney(
				stepId = step.id.value,
				journey = journey?.let {
					TUserJourney(
						it,
						getIsBetterThanForUserJourneyInTransaction(it),
						step.event.name,
						step.name,
						step.event.id.value,
						step.id.value
					)
				},
				hasRecordedPositions = (recordedCounts[step.id.value] ?: 0) >= 2
			)
		}
	}

	fun getParticipationStepJourneys(
		participation: EventParticipation
	): List<TEventCallerParticipationStepJourney> = transaction(db) {
		val open = UsersEventsPositions.select(UsersEventsPositions.journeyStep)
			.where { UsersEventsPositions.participation eq participation.id }
			.withDistinct().mapNotNull { it[UsersEventsPositions.journeyStep]?.value }.toSet()
		val completed = EventParticipationStepJourney.find {
			EventParticipationStepJourneys.participation eq participation.id
		}.associateBy { it.step.id.value }
		val ids = open + completed.keys
		if (ids.isEmpty()) return@transaction emptyList()
		EventJourneyStep.find { EventJourneySteps.id inList ids }.sortedBy { it.position }.map { step ->
			TEventCallerParticipationStepJourney(
				stepId = step.id.value,
				journey = completed[step.id.value]?.journey?.let {
					TUserJourney(
						it,
						getIsBetterThanForUserJourneyInTransaction(it),
						step.event.name,
						step.name,
						step.event.id.value,
						step.id.value
					)
				},
				hasRecordedPositions = step.id.value in open
			)
		}
	}

	fun describeJourney(journey: UserJourney): TUserJourney = transaction(db) {
		val event = journey.event
		val step = journey.eventJourneyStep?.takeIf { it.event.id == event?.id }
		TUserJourney(
			journey,
			getIsBetterThanForUserJourneyInTransaction(journey),
			event?.name,
			step?.name,
			event?.id?.value,
			step?.id?.value
		)
	}

	suspend fun deleteUserJourney(userJourney: UserJourney) {
		transaction(db) { userJourney.delete() }
		storageService.delete(userJourney.journey)
	}

	fun getUserJourney(caller: User, userJourneyId: Int): UserJourney? {
		return transaction(db) {
			UserJourney.find { (UsersJourneys.id eq userJourneyId) and (UsersJourneys.user eq caller.id) }.firstOrNull()?.load(UserJourney::user, User::association)
		} getIfAllowed caller
	}

	fun getUserJourneys(caller: User, userId: Int, searchParams: SearchParam): List<UserJourney> = transaction(db) {
		UserJourney.wrapRows(
			UsersJourneys
				.innerJoin(Users, { Users.id }, { UsersJourneys.user }, { Users.association eq caller.association.id })
				.selectAll()
				.where(UsersJourneys.user eq userId)
				.applyParam(searchParams)
		).toList()
	}

	fun countUserJourneys(userId: Int, searchParams: SearchParam): Long = transaction(db) {
		UsersJourneys
			.selectAll().where { UsersJourneys.user eq userId }
			.applyParam(searchParams, pagination = false)
			.count()
	}

	private fun calculatePercentage(value: Double, otherValues: List<Double>): Double {
		val countBetter = otherValues.count { it <= value }
		return (countBetter.toDouble() / otherValues.size.toDouble()) * 100
	}

	private fun getValueForKey(journey: UserJourney, key: String): Double? {
		return when (key) {
			"max_speed" -> journey.maxSpeed
			"avg_speed" -> journey.avgSpeed
			"min_elevation" -> journey.minElevation
			"max_elevation" -> journey.maxElevation
			"total_elevation_gain" -> journey.totalElevationGain
			"total_elevation_loss" -> journey.totalElevationLoss
			"avg_g_force" -> journey.avgGForce
			"max_g_force" -> journey.maxGForce
			else -> null
		}
	}

	fun getIsBetterThanForUserJourney(userJourney: UserJourney?): Map<String, Double>? = transaction(db) {
		getIsBetterThanForUserJourneyInTransaction(userJourney)
	}

	private fun getIsBetterThanForUserJourneyInTransaction(userJourney: UserJourney?): Map<String, Double>? {
		if (userJourney == null) {
			return null
		}

		val event = userJourney.event ?: return null
		val step = userJourney.eventJourneyStep
		val othersJourneys = if (step != null) {
			if (step.event.id.value != event.id.value) {
				return null
			}

			EventParticipationStepJourney.find {
				EventParticipationStepJourneys.step eq step.id
			}.mapNotNull { row ->
				if (!row.participation.isJoined) return@mapNotNull null
				val otherJourney = row.journey
				if (otherJourney.id.value == userJourney.id.value) return@mapNotNull null
				val otherEvent = otherJourney.event
				val otherStep = otherJourney.eventJourneyStep
				if (otherEvent?.id?.value != event.id.value || otherStep?.id?.value != step.id.value) {
					return@mapNotNull null
				}
				otherJourney
			}
		} else {
			EventParticipation.find {
				(EventParticipations.event eq event.id) and (EventParticipations.isJoined eq true)
			}.mapNotNull { participation ->
				val otherJourney = participation.journey ?: return@mapNotNull null
				if (otherJourney.id.value == userJourney.id.value) return@mapNotNull null
				if (otherJourney.event?.id?.value != event.id.value) return@mapNotNull null
				if (otherJourney.eventJourneyStep != null) return@mapNotNull null
				otherJourney
			}
		}

		if (othersJourneys.isEmpty()) {
			return emptyMap()
		}

		val hasBest = mutableMapOf<String, Double>()

		val valueMapping = mapOf(
			"max_speed" to userJourney.maxSpeed,
			"avg_speed" to userJourney.avgSpeed,
			"min_elevation" to userJourney.minElevation,
			"max_elevation" to userJourney.maxElevation,
			"total_elevation_gain" to userJourney.totalElevationGain,
			"total_elevation_loss" to userJourney.totalElevationLoss,
			"avg_g_force" to userJourney.avgGForce,
			"max_g_force" to userJourney.maxGForce
		)

		for ((key, value) in valueMapping) {
			value ?: continue

			val otherValues = othersJourneys.mapNotNull { getValueForKey(it, key) }
			hasBest[key] = calculatePercentage(value, otherValues)
		}

		return hasBest
	}

	private data class FilteringArtifacts(
		val smoothedStates: List<EkfState>,
		val origin: EkfJourney.Origin,
		val accelMetrics: List<AccelPreprocess.AccelMetrics?>
	)

	private data class JourneyComputation(
		val geoJson: Feature,
		val avgSpeed: Double,
		val totalElevationGain: Double,
		val totalElevationLoss: Double,
		val totalDistance: Double,
		val minElevation: Double,
		val maxElevation: Double,
		val totalTime: Long,
		val maxSpeed: Double,
		val avgGForce: Double,
		val maxGForce: Double
	)

	suspend fun terminateUserJourney(user: User, event: Event): UserJourney {
		val currentStep = transaction(db) { getCurrentEventStep(event.id.value) }
		return if (currentStep != null) {
			terminateUserJourney(user, event, currentStep.id.value)
		} else {
			terminateUserJourney(user, event, null)
		}
	}

	suspend fun terminateUserJourney(user: User, event: Event, stepId: Int?): UserJourney {
		if (stepId != null) {
			val stepExists = transaction(db) { getStepForEvent(event.id.value, stepId) != null }
			if (!stepExists) {
				throw EventJourneyStepNotFoundException("Étape $stepId introuvable")
			}
		}
		val raw = loadRawJourneySamples(user, event, stepId)
		if (raw.size < 2) {
			throw BadRequestException("Aucune position exploitable pour terminer le trajet")
		}

		val filtering = computeFilteringArtifacts(raw)
		val computed = buildJourneyComputation(raw, filtering.smoothedStates, filtering.origin, filtering.accelMetrics)
		val file = uploadUserJourney(computed.geoJson, event.id.value, user.id.value)
		val journey = persistJourney(user, event, stepId, file, computed)
		sendStopPosition(event.id.value, user.id.value)
		return journey
	}

	// A finished offline recording is never published to the live position channel.
	internal suspend fun importRecording(user: User, recording: OfflineRecording, digest: String): Int {
		if (recording.owner != user.id.value) throw RecordingDenied()
		val journal = recording.samples()
		val event = transaction(db) {
			recording.checkTarget(connection.connection as java.sql.Connection, digest)
			Event.findById(recording.event) ?: throw RecordingDenied()
		}
		// Prefer the live accelerometer sample when both channels saw the same fix.
		// Recovery never writes to the live channel or changes another step.
		val raw = if (recording.shared) {
			(loadRawJourneySamples(user, event, recording.step) + journal)
				.distinctBy { it.timeMillis }.sortedBy { it.timeMillis }
		} else journal
		val filter = computeFilteringArtifacts(raw)
		val computed = buildJourneyComputation(raw, filter.smoothedStates, filter.origin, filter.accelMetrics)
		val file = uploadUserJourney(computed.geoJson, recording.event, recording.owner)
		return try {
			persistJourney(user, event, recording.step, file, computed, recording, digest).id.value
		} catch (e: Exception) {
			// A duplicate or changed membership was detected before any row was inserted.
			if (e is AlreadyImported || e is RecordingDenied || e is RecordingConflict) {
				storageService.delete(file)
			}
			throw e
		}
	}

	private fun loadRawJourneySamples(user: User, event: Event, stepId: Int?): List<PositionSample> = transaction(db) {
		UserEventPosition.find {
			(UsersEventsPositions.user eq user.id) and
				(UsersEventsPositions.event eq event.id) and
				if (stepId == null) {
					UsersEventsPositions.journeyStep.isNull()
				} else {
					UsersEventsPositions.journeyStep eq stepId
				}
		}
			.orderBy(UsersEventsPositions.time to SortOrder.ASC)
			.map { pos ->
				PositionSample(
					timeMillis = pos.time.toEpochMilliseconds(),
					lat = pos.latitude,
					lon = pos.longitude,
					alt = pos.altitude,
					accuracyM = pos.accuracy,
					speedMps = pos.speed,
					ax = pos.accelerationX,
					ay = pos.accelerationY,
					az = pos.accelerationZ
				)
			}
	}

	private fun computeFilteringArtifacts(raw: List<PositionSample>): FilteringArtifacts {
		val ekfSamples = raw.map {
			EkfPositionSample(
				timeMillis = it.timeMillis,
				lat = it.lat,
				lon = it.lon,
				accuracyM = it.accuracyM,
				speedMps = it.speedMps
			)
		}
		val (smoothedStates, origin) = EkfJourney.smoothTrajectory(ekfSamples)
		val accelMetrics = AccelPreprocess.computeLinearAccelMetrics(
			samples = raw,
			gravityTauSeconds = 0.8,
			linLowPassTauSeconds = 0.15,
			spikeClampMS2 = 35.0
		)
		return FilteringArtifacts(smoothedStates, origin, accelMetrics)
	}

	private fun buildJourneyComputation(
		raw: List<PositionSample>,
		smoothedStates: List<EkfState>,
		origin: EkfJourney.Origin,
		accelMetrics: List<AccelPreprocess.AccelMetrics?>
	): JourneyComputation {
		val coord = mutableListOf<GeoJsonCoordinates>()
		val times = mutableListOf<JsonPrimitive>()
		val speedArr = mutableListOf<JsonPrimitive>()
		val rawLatArr = mutableListOf<JsonPrimitive>()
		val rawLonArr = mutableListOf<JsonPrimitive>()
		val rawAltArr = mutableListOf<JsonPrimitive>()
		val smoothedLatArr = mutableListOf<JsonPrimitive>()
		val smoothedLonArr = mutableListOf<JsonPrimitive>()
		val accuracyArr = mutableListOf<JsonPrimitive>()
		val gpsSpeedArr = mutableListOf<JsonElement>()
		val gpsSpeedValidArr = mutableListOf<JsonPrimitive>()
		val speedSourceArr = mutableListOf<JsonPrimitive>()
		val speedDeltaArr = mutableListOf<JsonElement>()
		val vxArr = mutableListOf<JsonPrimitive>()
		val vyArr = mutableListOf<JsonPrimitive>()
		val ekfSpeedArr = mutableListOf<JsonPrimitive>()
		val headingDegArr = mutableListOf<JsonPrimitive>()
		val dtArr = mutableListOf<JsonPrimitive>()
		val segmentDistanceArr = mutableListOf<JsonPrimitive>()
		val cumulativeDistanceArr = mutableListOf<JsonPrimitive>()
		val elevationDeltaArr = mutableListOf<JsonPrimitive>()
		val cumulativeElevationGainArr = mutableListOf<JsonPrimitive>()
		val cumulativeElevationLossArr = mutableListOf<JsonPrimitive>()
		val linAccelArr = mutableListOf<JsonElement>()
		val gForceArr = mutableListOf<JsonElement>()
		val jerkArr = mutableListOf<JsonElement>()
		val hasAccelMetricsArr = mutableListOf<JsonPrimitive>()

		var elevationGain = 0.0
		var elevationLoss = 0.0
		var minElevation = Double.POSITIVE_INFINITY
		var maxElevation = Double.NEGATIVE_INFINITY
		var prevAltitude: Double? = null
		var prevTimeMillis: Long? = null
		var prevState: EkfState? = null
		var cumulativeDistance = 0.0

		var maxSpeed = Double.NEGATIVE_INFINITY
		var totalSpeed = 0.0
		var speedCount = 0
		var gpsSpeedCount = 0
		var totalAccuracy = 0.0
		var accuracyCount = 0

		var maxGForce = Double.NEGATIVE_INFINITY
		var totalGForce = 0.0
		var gCount = 0

		var maxJerk = Double.NEGATIVE_INFINITY

		for (i in raw.indices) {
			val s = raw[i]
			val st = smoothedStates[i]

			val (latS, lonS) = EkfJourney.xyToLatLon(origin, st.x, st.y)
			rawLatArr.add(JsonPrimitive(s.lat))
			rawLonArr.add(JsonPrimitive(s.lon))
			rawAltArr.add(JsonPrimitive(s.alt))
			smoothedLatArr.add(JsonPrimitive(latS))
			smoothedLonArr.add(JsonPrimitive(lonS))
			accuracyArr.add(JsonPrimitive(s.accuracyM))
			if (s.accuracyM.isFinite()) {
				totalAccuracy += s.accuracyM
				accuracyCount++
			}

			coord.add(listOf(lonS, latS, s.alt))
			times.add(JsonPrimitive(Instant.fromEpochMilliseconds(s.timeMillis).toString()))

			val gpsSpeed = s.speedMps?.takeIf { it.isFinite() && it >= 0.0 }
			val gpsSpeedValid = gpsSpeed != null
			if (gpsSpeedValid) gpsSpeedCount++

			val ekfSpeed = hypot(st.vx, st.vy)
			val v = gpsSpeed ?: ekfSpeed
			speedArr.add(JsonPrimitive(v))
			gpsSpeedArr.add(if (gpsSpeedValid) JsonPrimitive(gpsSpeed) else JsonNull)
			gpsSpeedValidArr.add(JsonPrimitive(gpsSpeedValid))
			speedSourceArr.add(JsonPrimitive(if (gpsSpeedValid) "gps" else "ekf"))
			speedDeltaArr.add(if (gpsSpeedValid) JsonPrimitive(gpsSpeed - ekfSpeed) else JsonNull)
			vxArr.add(JsonPrimitive(st.vx))
			vyArr.add(JsonPrimitive(st.vy))
			ekfSpeedArr.add(JsonPrimitive(ekfSpeed))
			headingDegArr.add(JsonPrimitive(Math.toDegrees(atan2(st.vy, st.vx))))

			val dtSeconds = if (prevTimeMillis == null) 0.0 else max(0.0, (s.timeMillis - prevTimeMillis).toDouble() / 1000.0)
			dtArr.add(JsonPrimitive(dtSeconds))
			prevTimeMillis = s.timeMillis

			val segmentDistance = if (prevState == null) 0.0 else hypot(st.x - prevState.x, st.y - prevState.y)
			segmentDistanceArr.add(JsonPrimitive(segmentDistance))
			cumulativeDistance += segmentDistance
			cumulativeDistanceArr.add(JsonPrimitive(cumulativeDistance))
			prevState = st

			val elevationDelta = if (prevAltitude == null) 0.0 else s.alt - prevAltitude
			elevationDeltaArr.add(JsonPrimitive(elevationDelta))
			if (prevAltitude != null) {
				val dh = s.alt - prevAltitude
				if (dh >= 0) elevationGain += dh else elevationLoss += -dh
			}
			prevAltitude = s.alt
			cumulativeElevationGainArr.add(JsonPrimitive(elevationGain))
			cumulativeElevationLossArr.add(JsonPrimitive(elevationLoss))
			minElevation = min(minElevation, s.alt)
			maxElevation = max(maxElevation, s.alt)

			maxSpeed = max(maxSpeed, v)
			totalSpeed += v
			speedCount++

			val am = accelMetrics[i]
			if (am != null) {
				val g = am.gForce
				maxGForce = max(maxGForce, g)
				totalGForce += g
				gCount++

				val jerkAbs = abs(am.jerk)
				maxJerk = max(maxJerk, jerkAbs)

				linAccelArr.add(JsonPrimitive(am.linMag))
				gForceArr.add(JsonPrimitive(g))
				jerkArr.add(JsonPrimitive(am.jerk))
				hasAccelMetricsArr.add(JsonPrimitive(true))
			} else {
				linAccelArr.add(JsonNull)
				gForceArr.add(JsonNull)
				jerkArr.add(JsonNull)
				hasAccelMetricsArr.add(JsonPrimitive(false))
			}
		}

		if (coord.isEmpty() || times.isEmpty()) {
			throw BadRequestException("Aucune position exploitable pour terminer le trajet")
		}

		val avgSpeed = if (speedCount > 0) totalSpeed / speedCount else 0.0
		val avgGForce = if (gCount > 0) totalGForce / gCount else 0.0
		val maxGForceSafe = if (maxGForce.isFinite()) maxGForce else 0.0
		val maxJerkSafe = if (maxJerk.isFinite()) maxJerk else 0.0
		val meanAccuracy = if (accuracyCount > 0) totalAccuracy / accuracyCount else 0.0

		val totalTime = (Instant.parse(times.last().content) - Instant.parse(times.first().content)).inWholeSeconds
		val totalDistance = calculateDistance(coord)

		val geoJson = Feature(
			geometry = LineString(coord),
			properties = JsonObject(
				mapOf(
					"coordTimes" to JsonArray(times),
					"speed" to JsonArray(speedArr),
					"rawLatitude" to JsonArray(rawLatArr),
					"rawLongitude" to JsonArray(rawLonArr),
					"rawAltitude" to JsonArray(rawAltArr),
					"smoothedLatitude" to JsonArray(smoothedLatArr),
					"smoothedLongitude" to JsonArray(smoothedLonArr),
					"accuracyM" to JsonArray(accuracyArr),
					"gpsSpeedMps" to JsonArray(gpsSpeedArr),
					"gpsSpeedValid" to JsonArray(gpsSpeedValidArr),
					"speedSource" to JsonArray(speedSourceArr),
					"speedDeltaGpsMinusEkfMps" to JsonArray(speedDeltaArr),
					"ekfVxMps" to JsonArray(vxArr),
					"ekfVyMps" to JsonArray(vyArr),
					"ekfSpeedMps" to JsonArray(ekfSpeedArr),
					"headingDeg" to JsonArray(headingDegArr),
					"dtSeconds" to JsonArray(dtArr),
					"segmentDistanceM" to JsonArray(segmentDistanceArr),
					"cumulativeDistanceM" to JsonArray(cumulativeDistanceArr),
					"elevationDeltaM" to JsonArray(elevationDeltaArr),
					"cumulativeElevationGainM" to JsonArray(cumulativeElevationGainArr),
					"cumulativeElevationLossM" to JsonArray(cumulativeElevationLossArr),
					"linearAccelerationMps2" to JsonArray(linAccelArr),
					"gForce" to JsonArray(gForceArr),
					"jerkMps3" to JsonArray(jerkArr),
					"hasAccelMetrics" to JsonArray(hasAccelMetricsArr),
					"summary" to JsonObject(
						mapOf(
							"pointCount" to JsonPrimitive(coord.size),
							"totalTimeSeconds" to JsonPrimitive(totalTime),
							"totalDistanceMeters" to JsonPrimitive(totalDistance),
							"totalDistanceFromStateMeters" to JsonPrimitive(cumulativeDistance),
							"averageSpeedMps" to JsonPrimitive(avgSpeed),
							"maxSpeedMps" to JsonPrimitive(maxSpeed),
							"meanAccuracyM" to JsonPrimitive(meanAccuracy),
							"samplesWithValidGpsSpeed" to JsonPrimitive(gpsSpeedCount),
							"samplesWithAccelMetrics" to JsonPrimitive(gCount),
							"totalElevationGainM" to JsonPrimitive(elevationGain),
							"totalElevationLossM" to JsonPrimitive(elevationLoss),
							"minElevationM" to JsonPrimitive(minElevation),
							"maxElevationM" to JsonPrimitive(maxElevation),
							"averageGForce" to JsonPrimitive(avgGForce),
							"maxGForce" to JsonPrimitive(maxGForceSafe),
							"maxAbsJerkMps3" to JsonPrimitive(maxJerkSafe)
						)
					)
				)
			)
		).apply {
			bbox = getBoundingBox()
		}

		return JourneyComputation(
			geoJson = geoJson,
			avgSpeed = avgSpeed,
			totalElevationGain = elevationGain,
			totalElevationLoss = elevationLoss,
			totalDistance = totalDistance,
			minElevation = minElevation,
			maxElevation = maxElevation,
			totalTime = totalTime,
			maxSpeed = maxSpeed,
			avgGForce = avgGForce,
			maxGForce = maxGForceSafe
		)
	}

	private fun persistJourney(
		user: User,
		event: Event,
		stepId: Int?,
		file: String,
		computed: JourneyComputation,
		recording: OfflineRecording? = null,
		digest: String? = null
	): UserJourney {
		return transaction(db) {
			val sql = connection.connection as java.sql.Connection
			recording?.checkTarget(sql, requireNotNull(digest))
			val participation = EventParticipation.find {
				(EventParticipations.user eq user.id) and (EventParticipations.event eq event.id)
			}.first()
			val step = stepId?.let {
				EventJourneyStep.find {
					(EventJourneySteps.id eq it) and (EventJourneySteps.event eq event.id)
				}.limit(1).firstOrNull() ?: throw BadRequestException("Étape introuvable")
			}
			if (step == null) {
				UserJourney.find {
					(UsersJourneys.user eq user.id) and
						(UsersJourneys.event eq event.id) and
						UsersJourneys.eventJourneyStep.isNull()
				}.forEach { existing ->
					existing.event = null
					existing.eventJourneyStep = null
				}
			}
			UserJourney.new {
				this.journey = file
				if (recording != null) this.createdAt = Instant.fromEpochMilliseconds(recording.points.first().first())
				this.avgSpeed = computed.avgSpeed
				this.totalElevationGain = computed.totalElevationGain
				this.totalElevationLoss = computed.totalElevationLoss
				this.totalDistance = computed.totalDistance
				this.minElevation = computed.minElevation
				this.maxElevation = computed.maxElevation
				this.totalTime = computed.totalTime
				this.maxSpeed = computed.maxSpeed

				this.avgGForce = computed.avgGForce
				this.maxGForce = computed.maxGForce

				this.user = user
				this.event = event
				this.eventJourneyStep = step
				this.name = if (step != null) {
					"${event.name} x ${step.name?.takeIf { it.isNotBlank() } ?: "Étape ${step.position}"}"
				} else {
					event.name
				}
			}.apply {
				attachRiderBike(sql, user.id.value, this.id.value, computed.geoJson, recording?.bike)
				if (recording != null) {
					sql.prepareStatement("UPDATE users_journeys SET offline_digest=? WHERE id_user_journey=?").use {
						it.setString(1, digest)
						it.setInt(2, this.id.value)
						check(it.executeUpdate() == 1)
					}
				}
				if (step != null) {
					val existingStepJourney = EventParticipationStepJourney.find {
						(EventParticipationStepJourneys.participation eq participation.id) and
							(EventParticipationStepJourneys.step eq step.id)
					}.limit(1).firstOrNull()

					if (existingStepJourney != null) {
						existingStepJourney.journey = this
					} else {
						EventParticipationStepJourney.new {
							this.participation = participation
							this.step = step
							this.journey = this@apply
						}
					}
				}

				if (step == null || step.isCurrent) {
					participation.journey = this
				}

				if (recording == null || recording.shared) UsersEventsPositions.deleteWhere {
					(UsersEventsPositions.user eq user.id) and
						(UsersEventsPositions.event eq event.id) and
						if (step == null) {
							UsersEventsPositions.journeyStep.isNull()
						} else {
							UsersEventsPositions.journeyStep eq step.id
						}
				}
			}
		}
	}


	private suspend fun uploadUserJourney(geoJson: GeoJson, eventId: Int, userId: Int): String {
		val json = json.encodeToString(geoJson).toByteArray()
		val path = "e/$eventId/u/$userId/j-${UUID.randomUUID()}"
		storageService.store(json, path, "application/geo+json")
		return path
	}
}