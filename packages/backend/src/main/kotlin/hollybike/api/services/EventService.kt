/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.services

import org.jetbrains.exposed.v1.jdbc.*
import hollybike.api.database.addtime
import hollybike.api.database.now
import hollybike.api.exceptions.*
import hollybike.api.services.club.pollPublication
import hollybike.api.repository.*
import hollybike.api.services.group.invalidateRidePlans
import hollybike.api.services.group.resetRideTiming
import hollybike.api.repository.Event
import hollybike.api.repository.EventParticipation
import hollybike.api.services.storage.StorageService
import hollybike.api.types.event.participation.EEventRole
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.event.Difficulty
import hollybike.api.types.event.activities
import hollybike.api.types.event.TEventSummary
import hollybike.api.types.event.TEventFinances
import hollybike.api.types.user.EUserScope
import hollybike.api.types.websocket.DeleteEventNotification
import hollybike.api.types.websocket.EventStatusUpdateNotification
import hollybike.api.types.websocket.NewEventNotification
import hollybike.api.types.websocket.UpdateEventNotification
import hollybike.api.utils.search.SearchParam
import hollybike.api.utils.search.applyParam
import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.response.*
import kotlinx.coroutines.runBlocking
import kotlin.time.Clock
import kotlin.time.Instant
import org.jetbrains.exposed.v1.dao.load
import org.jetbrains.exposed.v1.dao.with
import org.jetbrains.exposed.v1.core.*
import org.jetbrains.exposed.v1.core.eq
import org.jetbrains.exposed.v1.core.greater
import org.jetbrains.exposed.v1.core.greaterEq
import org.jetbrains.exposed.v1.core.less
import org.jetbrains.exposed.v1.core.neq
import org.jetbrains.exposed.v1.jdbc.transactions.suspendTransaction
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.util.*
import kotlin.time.Duration.Companion.hours

private object AgendaSeats : Table("event_waitlist") {
	val event = reference("event", Events)
	val member = reference("member", Users)
	val deadline = long("deadline").nullable()
}

class EventService(
	private val db: Database,
	private val storageService: StorageService,
	private val notificationService: NotificationService
) {
	private fun checkEventTextFields(name: String, description: String?): Result<Unit> {
		if (name.isBlank()) {
			return Result.failure(InvalidEventNameException("Le nom de l'événement ne peut pas être vide"))
		}

		if (name.length > 100) {
			return Result.failure(InvalidEventNameException("Le nom de l'événement ne peut pas dépasser 100 caractères"))
		}

		if (description != null && description.isBlank()) {
			return Result.failure(InvalidEventDescriptionException("La description de l'événement ne peut pas être vide"))
		}

		if (description != null && description.length > 1000) {
			return Result.failure(InvalidEventDescriptionException("La description de l'événement ne peut pas dépasser 1000 caractères"))
		}

		return Result.success(Unit)
	}

	private fun checkEventInputDates(
		startDate: Instant,
		endDate: Instant? = null
	): Result<Unit> {
		if (endDate == null) {
			return Result.success(Unit)
		}

		if (startDate >= endDate) {
			return Result.failure(InvalidDateException("La date de fin doit être après la date de début"))
		}

		return Result.success(Unit)
	}

	private fun findEventIfOrganizer(eventId: Int, user: User): Result<Event> {
		val event = Event.find {
			Events.id eq eventId and eventUserCondition(user)
		}.with(Event::owner, Event::participants, EventParticipation::user, Event::association).firstOrNull()
			?: return Result.failure(
				EventNotFoundException("Event $eventId introuvable")
			)

		if (user.scope === EUserScope.Root) {
			return Result.success(event)
		}

		val participation = event.participants.find { it.user.id == user.id }
			?: return Result.failure(EventActionDeniedException("Vous ne participez pas à cet événement"))

		if (!participation.isJoined || participation.role != EEventRole.Organizer) {
			return Result.failure(EventActionDeniedException("Seul l'organisateur peut modifier l'événement"))
		}

		return Result.success(event)
	}

	fun eventUserCondition(caller: User): Op<Boolean> {
		return if (caller.scope !== EUserScope.Root) {
			(
				(((Events.owner eq caller.id) and (Events.status eq EEventStatus.Pending.value)) or
					(Events.status neq EEventStatus.Pending.value)) and
					(Events.association eq caller.association.id))
		} else {
			object : Op<Boolean>() {
				override fun toQueryBuilder(queryBuilder: QueryBuilder) {
					queryBuilder.append("true")
				}
			}
		}
	}

	private fun eventsQuery(caller: User, searchParam: SearchParam, pagination: Boolean = true): Query {
		val participation = EventParticipations.alias("participation")
		val participant = Users.alias("participant")

		val eventsQuery = Events.innerJoin(
			Associations,
			{ association },
			{ Associations.id }
		).innerJoin(
			Users,
			{ Events.owner },
			{ Users.id }
		).leftJoin(
			participation,
			{ participation[EventParticipations.event] },
			{ Events.id },
		).leftJoin(
			participant,
			{ participant[Users.id] },
			{ participation[EventParticipations.user] },
			{ participation[EventParticipations.isJoined] eq true }
		).select(Events.columns + Users.columns + Associations.columns)
			.applyParam(searchParam, pagination).withDistinct()

		if (caller.scope != EUserScope.Root) {
			eventsQuery.andWhere {
				eventUserCondition(caller)
			}
		}

		return eventsQuery
	}

	private fun participatingEventsQuery(
		caller: User,
		searchParam: SearchParam,
		includeWaitlist: Boolean,
		time: Instant,
		pagination: Boolean = true
	): Query {
		val participation = EventParticipations.alias("participation")
		val participant = Users.alias("participant")
		val searchParamWithoutSort = searchParam.copy(sort = emptyList())
		val sortBucket = participatingEventSortBucket()
		val upcomingSortDate = participatingUpcomingSortDate()
		val pastSortDate = participatingPastSortDate()

		val joined = Events.innerJoin(
			Associations,
			{ association },
			{ Associations.id }
		).innerJoin(
			Users,
			{ Events.owner },
			{ Users.id }
		).leftJoin(
			participation,
			{ participation[EventParticipations.event] },
			{ Events.id },
		).leftJoin(
			participant,
			{ participant[Users.id] },
			{ participation[EventParticipations.user] },
			{ participation[EventParticipations.isJoined] eq true }
		)
		// Join only this member’s current requests, before DISTINCT and pagination.
		// The (event, member) constraint guarantees at most one matching seat.
		val source = if (includeWaitlist) {
			joined.leftJoin(AgendaSeats, { Events.id }, { AgendaSeats.event }) {
				(AgendaSeats.member eq caller.id) and
					(Events.status eq EEventStatus.Scheduled.value) and (Events.startDateTime greater time) and
					(AgendaSeats.deadline.isNull() or (AgendaSeats.deadline greater time.toEpochMilliseconds()))
			}
		} else joined
		val columns = Events.columns + Users.columns + Associations.columns + listOf(sortBucket, upcomingSortDate, pastSortDate)
		val eventsQuery = source.select(if (includeWaitlist) columns + listOf(AgendaSeats.member, AgendaSeats.deadline) else columns)
			.applyParam(searchParamWithoutSort, pagination)
			.withDistinct()
		if (includeWaitlist) {
			eventsQuery.andWhere { (participant[Users.id] eq caller.id) or AgendaSeats.member.isNotNull() }
			// An expiring offer must be visible even for a trip on a later page.
			eventsQuery.orderBy(AgendaSeats.deadline to SortOrder.ASC_NULLS_LAST)
		}
		eventsQuery.orderBy(
			sortBucket to SortOrder.ASC,
			upcomingSortDate to SortOrder.ASC,
			pastSortDate to SortOrder.DESC,
			Events.id to SortOrder.ASC
		)

		eventsQuery.andWhere { eventUserCondition(caller) }

		return eventsQuery
	}

	private fun participatingEventSortBucket() = object : ExpressionWithColumnType<Int>() {
		override val columnType: IColumnType<Int>
			get() = IntegerColumnType()

		override fun toQueryBuilder(queryBuilder: QueryBuilder) {
			queryBuilder.append("CASE WHEN ")
			queryBuilder.append(
				Events.status,
				" NOT IN (",
				EEventStatus.Cancelled.value.toString(),
				", ",
				EEventStatus.Finished.value.toString(),
				")"
			)
			queryBuilder.append(" AND (")
			queryBuilder.append(Events.startDateTime, " >= ", now())
			queryBuilder.append(" OR (")
			queryBuilder.append(Events.status, " = ", EEventStatus.Scheduled.value.toString())
			queryBuilder.append(" AND ((")
			queryBuilder.append(Events.endDateTime, " IS NOT NULL AND ", Events.endDateTime, " >= ", now())
			queryBuilder.append(") OR (")
			queryBuilder.append(Events.endDateTime, " IS NULL AND ", addtime(Events.startDateTime, 4.hours), " >= ", now())
			queryBuilder.append(")))")
			queryBuilder.append(") THEN 0 ELSE 1 END")
		}
	}

	private fun participatingUpcomingSortDate() = object : Expression<Instant?>() {
		override fun toQueryBuilder(queryBuilder: QueryBuilder) {
			queryBuilder.append("CASE WHEN ", participatingEventSortBucket(), " = 0 THEN ", Events.startDateTime, " ELSE NULL END")
		}
	}

	private fun participatingPastSortDate() = object : Expression<Instant?>() {
		override fun toQueryBuilder(queryBuilder: QueryBuilder) {
			queryBuilder.append(
				"CASE WHEN ",
				participatingEventSortBucket(),
				" = 1 THEN COALESCE(",
				Events.endDateTime,
				", ",
				Events.startDateTime,
				") ELSE NULL END"
			)
		}
	}

	suspend fun handleEventExceptions(exception: Throwable, call: ApplicationCall) {
		when (exception) {
			is hollybike.api.services.waitlist.WaitConflict -> call.respond(
				HttpStatusCode.Conflict,
				exception.message ?: "Place indisponible"
			)
			is EventNotFoundException -> call.respond(
				HttpStatusCode.NotFound,
				exception.message ?: "Évènement inconnu"
			)

			is EventActionDeniedException -> call.respond(
				HttpStatusCode.Forbidden,
				exception.message ?: "Action denied"
			)

			is InvalidDateException -> call.respond(
				HttpStatusCode.BadRequest,
				exception.message ?: "Date invalide"
			)

			is InvalidEventNameException -> call.respond(
				HttpStatusCode.BadRequest,
				exception.message ?: "Nom de l'évènement vide ou invalide"
			)

			is InvalidEventDescriptionException -> call.respond(
				HttpStatusCode.BadRequest,
				exception.message ?: "Description de l'événement invalide"
			)

			is BadRequestException -> call.respond(
				HttpStatusCode.BadRequest,
				exception.message ?: "Requete invalide"
			)
			is AlreadyParticipatingToEventException -> call.respond(
				HttpStatusCode.Conflict,
				exception.message ?: "Vous participer déjà à l'événement"
			)

			is NotParticipatingToEventException -> call.respond(
				HttpStatusCode.NotFound,
				exception.message ?: "Vous ne participez pas à l'évènements"
			)

			is JourneyNotFoundException -> call.respond(
				HttpStatusCode.NotFound,
				exception.message ?: "Trajet introuvable"
			)

			is EventJourneyStepNotFoundException -> call.respond(
				HttpStatusCode.NotFound,
				exception.message ?: "Étape introuvable"
			)

			is DuplicateEventJourneyStepException -> call.respond(
				HttpStatusCode.Conflict,
				exception.message ?: "Cette étape existe déjà"
			)

			else -> {
				exception.printStackTrace()
				call.respond(HttpStatusCode.InternalServerError, "Internal server error")
			}
		}
	}

	fun getAllEvents(caller: User, searchParam: SearchParam): List<Event> = transaction(db) {
		Event.wrapRows(
			eventsQuery(caller, searchParam)
		).with(Event::owner, Event::association, Event::participants, EventParticipation::user).toList()
	}

	fun countAllEvents(caller: User, searchParam: SearchParam): Long = transaction(db) {
		eventsQuery(caller, searchParam, pagination = false).count()
	}

	private fun futureEventsCondition(): Op<Boolean> {
		return (
			((Events.startDateTime greaterEq now()) or
				((Events.endDateTime neq null) and (Events.endDateTime greaterEq now())) or
				((Events.endDateTime eq null) and (addtime(Events.startDateTime, 4.hours) greaterEq now())))
			and
				(Events.status neq EEventStatus.Finished.value)
		)
	}

	fun getFutureEvents(caller: User, searchParam: SearchParam): List<Event> = transaction(db) {
		Event.wrapRows(
			eventsQuery(caller, searchParam).andWhere { futureEventsCondition() }
		).with(Event::owner, Event::association, Event::participants, EventParticipation::user).toList()
	}

	fun countFutureEvents(caller: User, searchParam: SearchParam): Long = transaction(db) {
		eventsQuery(caller, searchParam, pagination = false).andWhere { futureEventsCondition() }.count()
	}

	data class AgendaPage(val events: List<Event>, val total: Long, val waiting: Map<Int, Long?>?)

	fun getParticipatingEvents(caller: User, searchParam: SearchParam, includeWaitlist: Boolean): AgendaPage = transaction(db) {
		val time = Clock.System.now()
		val rows = participatingEventsQuery(caller, searchParam, includeWaitlist, time).toList()
		// Keep the seat from the same row as the event. Otherwise an offer
		// expiring during pagination could look like a confirmed registration.
		val waiting = if (includeWaitlist) {
			rows.filter { it.getOrNull(AgendaSeats.member) != null }
				.associate { it[Events.id].value to it[AgendaSeats.deadline] }
		} else null
		val events = Event.wrapRows(SizedCollection(rows))
			.with(Event::owner, Event::association, Event::participants, EventParticipation::user).toList()
		val total = participatingEventsQuery(caller, searchParam, includeWaitlist, time, pagination = false).count()
		AgendaPage(events, total, waiting)
	}

	private fun archivedEventsCondition(): Op<Boolean> {
		return (Events.status eq EEventStatus.Finished.value) or
			((Events.startDateTime less now()) and
				(((Events.endDateTime neq null) and (Events.endDateTime less now())) or
					((Events.endDateTime eq null) and (addtime(Events.startDateTime, 4.hours) less now()))))
	}

	fun getArchivedEvents(caller: User, searchParam: SearchParam): List<Event> = transaction(db) {
		Event.wrapRows(
			eventsQuery(caller, searchParam).andWhere { archivedEventsCondition() }
		).with(Event::owner, Event::association, Event::participants, EventParticipation::user).toList()
	}

	fun countArchivedEvents(caller: User, searchParam: SearchParam): Long = transaction(db) {
		eventsQuery(caller, searchParam, pagination = false).andWhere { archivedEventsCondition() }.count()
	}

	fun summary(caller: User, id: Int, expenseService: ExpenseService): TEventSummary? = transaction(db) {
		val event = getEvent(caller, id) ?: return@transaction null
		val joined = event.participants.filter { it.isJoined }
		val riders = joined.map { it.user.id }.toSet()
		val visibleOwners = if (caller.id in riders) event.participants.toList()
			else event.participants.filter { it.isImagesPublic }
		val photos = EventImage.count((EventImages.event eq id) and
			(EventImages.owner inList visibleOwners.map { it.user.id }))
		val steps = getEventJourneyStepsForEvent(id).map { it.journey }
		val tracks = UsersJourneys.select(UsersJourneys.user, UsersJourneys.totalDistance, UsersJourneys.totalTime)
			.where { (UsersJourneys.event eq id) and (UsersJourneys.user inList riders) }.toList()
		// Positions are removed when the recording is finalized. Count riders, never GPS samples.
		val open = UsersEventsPositions.select(UsersEventsPositions.user).withDistinct()
			.where { (UsersEventsPositions.event eq id) and (UsersEventsPositions.user inList riders) }.count()
		val finances = if (expenseService.authorizeBudget(caller, event)) {
			val spent = Expenses.select(Expenses.amount).where { Expenses.event eq id }
				.sumOf { it[Expenses.amount].toLong() }
			TEventFinances(event.budget, spent)
		} else null
		TEventSummary(
			participants = joined.size,
			completedRiders = tracks.map { it[UsersJourneys.user] }.distinct().size,
			openRecordings = open.toInt(),
			steps = steps.size,
			plannedMeters = steps.takeIf { it.isNotEmpty() && it.all { j -> j.totalDistance != null } }
				?.sumOf { it.totalDistance!!.toLong() },
			elevationGainMeters = steps.takeIf { it.isNotEmpty() && it.all { j -> j.totalElevationGain != null } }
				?.sumOf { it.totalElevationGain!! },
			recordedMeters = tracks.takeIf { it.isNotEmpty() && it.all { row -> row[UsersJourneys.totalDistance] != null } }
				?.sumOf { it[UsersJourneys.totalDistance]!! },
			recordedSeconds = tracks.takeIf { it.isNotEmpty() && it.all { row -> row[UsersJourneys.totalTime] != null } }
				?.sumOf { it[UsersJourneys.totalTime]!! },
			photos = photos,
			finances = finances
		)
	}

	fun getEventWithParticipation(caller: User, id: Int): Triple<Event, EventParticipation?, List<EventJourneyStep>>? = transaction(db) {
		val eventRow = Events.innerJoin(
			Users,
			{ owner },
			{ Users.id }
		).leftJoin(
			EventParticipations,
			{ Events.id },
			{ event },
			{ (EventParticipations.user eq caller.id) and (EventParticipations.isJoined eq true) }
		).selectAll().where {
			Events.id eq id and eventUserCondition(caller)
		}.firstOrNull() ?: return@transaction null

		val event = Event.wrapRow(eventRow).load(
			Event::owner,
			Event::association,
		)
		val callerParticipation = eventRow.getOrNull(EventParticipations.id)?.let {
			EventParticipation.wrapRow(eventRow).load(
				EventParticipation::user,
				EventParticipation::journey,
				EventParticipation::recordedPositions
			)
		}
		val steps = getEventJourneyStepsForEvent(event.id.value)
		if (callerParticipation != null && callerParticipation.journey == null && steps.isEmpty()) {
			val fallbackJourney = UserJourney.find {
				(UsersJourneys.user eq callerParticipation.user.id) and
					(UsersJourneys.event eq event.id) and
					UsersJourneys.eventJourneyStep.isNull()
			}.orderBy(UsersJourneys.createdAt to SortOrder.DESC).limit(1).firstOrNull()

			if (fallbackJourney != null) {
				callerParticipation.journey = fallbackJourney
			}
		}

		Triple(event, callerParticipation, steps)
	}

	private fun getEventJourneyStepsForEvent(eventId: Int): List<EventJourneyStep> {
		return EventJourneyStep.find {
			EventJourneySteps.event eq eventId
		}.with(
			EventJourneyStep::journey,
			Journey::start,
			Journey::end,
			Journey::destination
		).sortedBy { it.position }
	}

	private fun syncLegacyParticipationJourneysForCurrentStep(eventId: Int) {
		val currentStep = EventJourneyStep.find {
			(EventJourneySteps.event eq eventId) and (EventJourneySteps.isCurrent eq true)
		}.limit(1).firstOrNull()
		val eventEntity = Event.findById(eventId) ?: return

		EventParticipation.find { EventParticipations.event eq eventId }.forEach { participation ->
			val mappedJourney = currentStep?.let { step ->
				EventParticipationStepJourney.find {
					(EventParticipationStepJourneys.participation eq participation.id) and
						(EventParticipationStepJourneys.step eq step.id)
				}.limit(1).firstOrNull()?.journey
			} ?: UserJourney.find {
				(UsersJourneys.user eq participation.user.id) and
					(UsersJourneys.event eq eventEntity.id) and
					UsersJourneys.eventJourneyStep.isNull()
			}.orderBy(UsersJourneys.createdAt to SortOrder.DESC).limit(1).firstOrNull()

			if (currentStep == null && mappedJourney != null && mappedJourney.eventJourneyStep != null) {
				participation.journey = null
				return@forEach
			}

			participation.journey = mappedJourney
		}
	}

	private fun linkUnsteppedJourneysToCreatedFirstStep(event: Event, createdStep: EventJourneyStep) {
		EventParticipation.find {
			(EventParticipations.event eq event.id) and (EventParticipations.isJoined eq true)
		}.forEach { participation ->
			val journey = participation.journey ?: return@forEach

			if (journey.event?.id?.value != event.id.value) {
				return@forEach
			}

			if (journey.eventJourneyStep != null) {
				return@forEach
			}

			journey.eventJourneyStep = createdStep
			journey.name = "${event.name} x ${createdStep.name?.takeIf { it.isNotBlank() } ?: "Étape ${createdStep.position}"}"

			val existing = EventParticipationStepJourney.find {
				(EventParticipationStepJourneys.participation eq participation.id) and
					(EventParticipationStepJourneys.step eq createdStep.id)
			}.limit(1).firstOrNull()

			if (existing == null) {
				EventParticipationStepJourney.new {
					this.participation = participation
					this.step = createdStep
					this.journey = journey
				}
			}
		}
	}

	fun getEventJourneySteps(caller: User, eventId: Int): Result<List<EventJourneyStep>> = transaction(db) {
		val event = Event.find {
			Events.id eq eventId and eventUserCondition(caller)
		}.firstOrNull() ?: return@transaction Result.failure(
			EventNotFoundException("Event $eventId introuvable")
		)
		Result.success(getEventJourneyStepsForEvent(event.id.value))
	}

	// Only the caller's requests for the visible page. A null deadline means
	// queued, an absent key means no active request. Listing never locks seats.
	fun callerWaitlist(caller: User, events: List<Event>): Map<Int, Long?> {
		val scheduled = events.filter { EEventStatus.fromEvent(it) == EEventStatus.Scheduled }
		if (scheduled.isEmpty()) return emptyMap()
		return transaction(db) {
			val slots = scheduled.joinToString(",") { "?" }
			val sql = """SELECT event, deadline FROM event_waitlist
				WHERE member = ? AND (deadline IS NULL OR deadline > ?) AND event IN ($slots)"""
			(connection.connection as java.sql.Connection).prepareStatement(sql).use { query ->
				query.setInt(1, caller.id.value)
				query.setLong(2, Clock.System.now().toEpochMilliseconds())
				scheduled.forEachIndexed { index, event -> query.setInt(index + 3, event.id.value) }
				query.executeQuery().use { rows ->
					buildMap {
						while (rows.next()) put(rows.getInt(1), rows.getObject(2) as Long?)
					}
				}
			}
		}
	}

	fun getCurrentJourneyDistances(eventIds: List<Int>): Map<Int, Int?> = transaction(db) {
		if (eventIds.isEmpty()) {
			return@transaction emptyMap()
		}

		val steps = EventJourneyStep.find {
			EventJourneySteps.event inList eventIds
		}.with(EventJourneyStep::journey)

		val summedDistancesByEvent = steps.groupBy { it.event.id.value }.mapValues { (_, eventSteps) ->
			var hasDistance = false
			val total = eventSteps.sumOf { step ->
				val distance = step.journey.totalDistance
				if (distance != null) {
					hasDistance = true
					distance
				} else {
					0
				}
			}
			if (hasDistance) total else null
		}

		eventIds.associateWith { summedDistancesByEvent[it] }
	}

	fun getEvent(caller: User, id: Int): Event? = transaction(db) {
		Event.find {
			Events.id eq id and eventUserCondition(caller)
		}.with(Event::owner, Event::participants, EventParticipation::user, Event::association).firstOrNull()
			?: return@transaction null
	}

	fun createEvent(
		caller: User,
		name: String,
		description: String?,
		startDate: Instant,
		endDate: Instant?,
		association: Association,
		reuseRoute: Int? = null,
		activity: String? = null,
		sectionId: Int? = null
	): Result<Event> {
		checkEventInputDates(startDate, endDate).onFailure { return Result.failure(it) }
		checkEventTextFields(name, description).onFailure { return Result.failure(it) }

		return transaction(db) {
			val template = if (reuseRoute == null) emptyList() else {
				val source = findEventIfOrganizer(reuseRoute, caller).getOrElse { return@transaction Result.failure(it) }
				if (source.association.id != association.id || EEventStatus.fromEvent(source) != EEventStatus.Finished) {
					return@transaction Result.failure(EventActionDeniedException("Choisissez une sortie terminée de cette association"))
				}
				val route = getEventJourneyStepsForEvent(reuseRoute)
				if (route.isEmpty() || route.any { it.journey.association.id != association.id }) {
					return@transaction Result.failure(BadRequestException("Itinéraire indisponible"))
				}
				route
			}
			val practice = activity ?: template.firstOrNull()?.event?.activity ?: "moto"
			if (!(connection.connection as java.sql.Connection).validSection(association.id.value, sectionId, practice)) {
				return@transaction Result.failure(BadRequestException("Activité ou section invalide"))
			}
			val createdEvent = Event.new {
				this.activity = practice
				this.sectionId = sectionId?.takeUnless { it == 0 }
				owner = caller
				this.association = association
				this.name = name
				this.description = description
				this.startDateTime = startDate
				this.endDateTime = endDate
				status = EEventStatus.Pending
			}

			// Share only the association's route references. Membership, personal
			// tracks, media, spending and live status belong to the old outing.
			template.forEachIndexed { index, old ->
				EventJourneyStep.new {
					event = createdEvent
					journey = old.journey
					this.name = old.name
					position = index + 1
					isCurrent = index == 0
					pauseMinutes = old.pauseMinutes
					this.activity = old.activity
					difficulty = old.difficulty
				}
			}
			EventParticipation.new {
				user = caller
				event = createdEvent
				role = EEventRole.Organizer
			}

			Result.success(
				createdEvent.load(Event::participants)
			)
		}
	}

	fun addJourneyStepToEvent(
		caller: User,
		eventId: Int,
		journeyId: Int,
		name: String?,
		position: Int?,
		activity: String? = null,
		difficulty: Difficulty? = null
	): Result<List<EventJourneyStep>> = transaction(db) {
		if (activity != null && activity !in activities || difficulty?.valid() == false) {
			return@transaction Result.failure(BadRequestException("Activité ou difficulté invalide"))
		}
		val event = findEventIfOrganizer(eventId, caller).getOrElse { return@transaction Result.failure(it) }
		val journey = Journey.find { (Journeys.id eq journeyId) and (Journeys.association eq event.association.id) }.firstOrNull() ?: return@transaction Result.failure(
			JourneyNotFoundException("Trajet $journeyId introuvable")
		)

		val currentSteps = getEventJourneyStepsForEvent(event.id.value).toMutableList()
		if (currentSteps.any { it.journey.id.value == journeyId }) {
			return@transaction Result.failure(DuplicateEventJourneyStepException("Ce trajet est déjà lié à cet événement"))
		}

		val normalizedName = name?.trim()?.takeIf { it.isNotBlank() }
		if (normalizedName != null && normalizedName.length > 255) {
			return@transaction Result.failure(BadRequestException("Le nom de l’étape dépasse 255 caractères"))
		}

		val insertPosition = when (position) {
			null -> currentSteps.size + 1
			else -> {
				if (position < 1 || position > currentSteps.size + 1) {
					return@transaction Result.failure(BadRequestException("Position d'étape invalide"))
				}
				position
			}
		}

		currentSteps.filter { it.position >= insertPosition }.asReversed().forEach { it.position += 1; it.flush() }

		event.updateDateTime = Clock.System.now()
		val createdStep = EventJourneyStep.new {
			this.event = event
			this.journey = journey
			this.name = normalizedName ?: "Étape $insertPosition"
			this.position = insertPosition
			this.activity = activity ?: event.activity
			this.difficulty = difficulty?.encoded()
			this.isCurrent = currentSteps.isEmpty()
		}
		currentSteps.filter { it.name.isNullOrBlank() }.forEach { existingStep ->
			existingStep.name = "Étape ${existingStep.position}"
		}
		if (currentSteps.isEmpty()) {
			linkUnsteppedJourneysToCreatedFirstStep(event, createdStep)
		}

		syncLegacyParticipationJourneysForCurrentStep(event.id.value)

		Result.success(getEventJourneyStepsForEvent(event.id.value))
	}

	fun removeJourneyStepFromEvent(
		caller: User,
		eventId: Int,
		stepId: Int
	): Result<List<EventJourneyStep>> = transaction(db) {
		val event = findEventIfOrganizer(eventId, caller).getOrElse { return@transaction Result.failure(it) }

		val step = EventJourneyStep.find {
			(EventJourneySteps.id eq stepId) and (EventJourneySteps.event eq eventId)
		}.firstOrNull() ?: return@transaction Result.failure(
			EventJourneyStepNotFoundException("Étape $stepId introuvable")
		)
		val sql = connection.connection as java.sql.Connection
		hollybike.api.services.waitlist.Registration.lock(sql, eventId)
		if (hollybike.api.services.access.hasClubInvitation(sql, eventId, stepId)) {
			return@transaction Result.failure(EventActionDeniedException(
				"Retirez d’abord les invitations interclubs de cette étape."
			))
		}
		if (EventParticipationStepJourney.count(EventParticipationStepJourneys.step eq step.id) > 0 ||
			UserJourney.count(UsersJourneys.eventJourneyStep eq step.id) > 0 ||
			UserEventPosition.count(UsersEventsPositions.journeyStep eq step.id) > 0) {
			return@transaction Result.failure(EventActionDeniedException(
				"Cette étape contient des enregistrements et ne peut pas être retirée."
			))
		}

		val removedPosition = step.position
		val wasCurrent = step.isCurrent
		event.updateDateTime = Clock.System.now()
		step.delete()

		val remaining = getEventJourneyStepsForEvent(eventId).toMutableList()
		remaining.filter { it.position > removedPosition }.forEach { it.position -= 1; it.flush() }

		if (wasCurrent && remaining.isNotEmpty()) {
			remaining.forEach { it.isCurrent = false }
			val nextStep = remaining.firstOrNull { it.position == removedPosition }
			if (nextStep != null) {
				nextStep.isCurrent = true
			} else {
				remaining.maxByOrNull { it.position }?.let { it.isCurrent = true }
			}
		}

		syncLegacyParticipationJourneysForCurrentStep(eventId)

		Result.success(getEventJourneyStepsForEvent(eventId))
	}

	fun renameJourneyStep(
		caller: User,
		eventId: Int,
		stepId: Int,
		name: String?,
		activity: String? = null,
		difficulty: Difficulty? = null
	): Result<List<EventJourneyStep>> = transaction(db) {
		Events.select(Events.id).where { Events.id eq eventId }.forUpdate().firstOrNull()
		if (activity != null && activity !in activities || difficulty?.valid() == false) {
			return@transaction Result.failure(BadRequestException("Activité ou difficulté invalide"))
		}
		findEventIfOrganizer(eventId, caller).getOrElse { return@transaction Result.failure(it) }

		val step = EventJourneyStep.find {
			(EventJourneySteps.id eq stepId) and (EventJourneySteps.event eq eventId)
		}.firstOrNull() ?: return@transaction Result.failure(
			EventJourneyStepNotFoundException("Étape $stepId introuvable")
		)

		val normalizedName = name?.trim()?.takeIf { it.isNotBlank() }
		if (normalizedName != null && normalizedName.length > 255) {
			return@transaction Result.failure(BadRequestException("Le nom de l’étape dépasse 255 caractères"))
		}
		if (activity != null && activity != step.activity) {
			if (EEventStatus.fromEvent(step.event) in listOf(EEventStatus.Now, EEventStatus.Finished)) {
				return@transaction Result.failure(BadRequestException("Étape déjà commencée"))
			}
			(connection.connection as java.sql.Connection).invalidateRidePlans(step = stepId)
			step.activity = activity
		}
		step.event.updateDateTime = Clock.System.now()
		if (difficulty != null) step.difficulty = difficulty.encoded()
		if (name != null || (activity == null && difficulty == null)) step.name = normalizedName
		Result.success(getEventJourneyStepsForEvent(eventId))
	}

	fun setCurrentJourneyStep(
		caller: User,
		eventId: Int,
		stepId: Int
	): Result<List<EventJourneyStep>> = transaction(db) {
		findEventIfOrganizer(eventId, caller).getOrElse { return@transaction Result.failure(it) }

		val step = EventJourneyStep.find {
			(EventJourneySteps.id eq stepId) and (EventJourneySteps.event eq eventId)
		}.firstOrNull() ?: return@transaction Result.failure(
			EventJourneyStepNotFoundException("Étape $stepId introuvable")
		)

		EventJourneyStep.find { EventJourneySteps.event eq eventId }.filter { it.isCurrent }.forEach {
			it.isCurrent = false
			it.flush()
		}
		step.event.updateDateTime = Clock.System.now()
		step.isCurrent = true
		syncLegacyParticipationJourneysForCurrentStep(eventId)

		Result.success(getEventJourneyStepsForEvent(eventId))
	}

	suspend fun updateEvent(
		caller: User,
		eventId: Int,
		name: String,
		description: String?,
		startDate: Instant,
		endDate: Instant?,
		budget: Int?,
		publish: Boolean = false,
		revision: Long? = null,
		pauses: Map<Int, List<Int>> = emptyMap(),
		activity: String? = null,
		sectionId: Int? = null
	): Result<Event> {
		if (budget != null && budget < 0) return Result.failure(BadRequestException("Budget négatif"))
		checkEventInputDates(startDate, endDate).onFailure { return Result.failure(it) }
		checkEventTextFields(name, description).onFailure { return Result.failure(it) }

		var previous: EEventStatus? = null
		return transaction(db) {
				Events.select(Events.id).where { Events.id eq eventId }.forUpdate().firstOrNull()
				findEventIfOrganizer(eventId, caller).onFailure { return@transaction Result.failure(it) }
				.onSuccess { event ->
					if (!(connection.connection as java.sql.Connection).validSection(event.association.id.value,
							sectionId ?: event.sectionId, activity ?: event.activity)) {
						return@transaction Result.failure(BadRequestException("Activité ou section invalide"))
					}
					if (activity != null && activity != event.activity &&
						EEventStatus.fromEvent(event) in listOf(EEventStatus.Now, EEventStatus.Finished)) {
						return@transaction Result.failure(BadRequestException("Sortie déjà commencée"))
					}
					if (revision != null && revision != event.updateDateTime.toEpochMilliseconds()) {
						return@transaction Result.failure(BadRequestException("La sortie a changé. Actualisez avant de continuer."))
					}
					if (publish) {
						if (event.participants.none { it.isJoined && it.user.id == caller.id && it.role == EEventRole.Organizer }) {
							return@transaction Result.failure(EventActionDeniedException("Seul un organisateur peut publier la sortie"))
						}
						if (event.status !in listOf(EEventStatus.Pending, EEventStatus.Cancelled) || startDate <= Clock.System.now()) {
							return@transaction Result.failure(InvalidDateException("Vérifiez le statut et la date de départ avant publication"))
						}
					}
					val changes = if (pauses.isEmpty()) emptyMap() else {
						val steps = getEventJourneyStepsForEvent(eventId).associateBy { it.id.value }
						if (EEventStatus.fromEvent(event) in listOf(EEventStatus.Now, EEventStatus.Finished) ||
							pauses.any { (id, values) -> id !in steps || values.size !in 2..24 || values.any { it !in 0..360 } }) {
							return@transaction Result.failure(BadRequestException("Étape ou durée de pause invalide"))
						}
						pauses.mapKeys { (id, _) -> steps.getValue(id) }
					}
					// Compare at minute precision because the web calendar input does
					// not expose seconds and may normalize them when untouched.
					val hasDateChanges =
						event.startDateTime.epochSeconds / 60 != startDate.epochSeconds / 60 ||
							event.endDateTime?.epochSeconds?.div(60) != endDate?.epochSeconds?.div(60)
					if (hasDateChanges) {
						val now = Clock.System.now()
						val computedStatus = EEventStatus.fromEvent(event)
						val isInProgress = computedStatus == EEventStatus.Now
						val isTerminated = event.status == EEventStatus.Cancelled || computedStatus == EEventStatus.Finished

						if (isInProgress) {
							return@transaction Result.failure(
								InvalidDateException("Impossible de modifier les dates d'un événement en cours")
							)
						}

						if (isTerminated) {
							val startDateInPast = startDate < now
							val endDateInPast = endDate?.let { it < now } == true
							if (startDateInPast || endDateInPast) {
								return@transaction Result.failure(
									InvalidDateException("Pour un événement terminé, les dates modifiées ne peuvent pas être dans le passé")
								)
							}
						}
					}

					if (hasDateChanges || publish) {
						(connection.connection as java.sql.Connection).resetRideTiming(eventId)
					}
					changes.forEach { (step, values) ->
						val pauses = values.joinToString(",")
						if (step.pauseMinutes != pauses) {
							(connection.connection as java.sql.Connection).invalidateRidePlans(step = step.id.value)
							step.pauseMinutes = pauses
						}
					}
					previous = event.status
					event.apply {
						this.updateDateTime = Clock.System.now()
						if (publish) status = EEventStatus.Scheduled
						if (activity != null) this.activity = activity
						if (sectionId != null) this.sectionId = sectionId.takeUnless { it == 0 }
						this.name = name
						this.description = description
						// A text-only edit must not move an active sharing deadline
						// when a web calendar normalizes the seconds.
						if (hasDateChanges || EEventStatus.fromEvent(this) != EEventStatus.Now) {
							this.startDateTime = startDate
							this.endDateTime = endDate
						}
						this.budget = budget
					}

					if (publish && previous == EEventStatus.Pending) {
						event.flush()
						(connection.connection as java.sql.Connection).pollPublication(eventId)
					}
					Result.success(event)
				}
		}.apply {
			onSuccess { event ->
				if (publish && previous == EEventStatus.Pending) {
					notificationService.sendToAssociation(event.association.id.value, NewEventNotification(event), caller, event.sectionId)
				} else if (publish) {
					notificationService.send(event.participants.filter { it.isJoined }.map { it.user },
						EventStatusUpdateNotification(event, requireNotNull(previous)), caller)
				} else if(event.status == EEventStatus.Scheduled) {
					notificationService.send(
						event.participants.filter { it.isJoined }.map { it.user },
						UpdateEventNotification(event),
						caller
					)
				}
			}
		}
	}

	suspend fun updateEventStatus(caller: User, eventId: Int, status: EEventStatus): Result<Unit> = suspendTransaction(db = db) {
		Events.select(Events.id).where { Events.id eq eventId }.forUpdate().firstOrNull()
		val event = Event.find {
			Events.id eq eventId and eventUserCondition(caller)
		}.firstOrNull() ?: return@suspendTransaction Result.failure(EventNotFoundException("Event $eventId introuvable"))
		val currentStatus = EEventStatus.fromEvent(event)

		val participation = EventParticipation.find {
			(EventParticipations.user eq caller.id) and (EventParticipations.event eq eventId)
		}.firstOrNull()
			?: return@suspendTransaction Result.failure(EventActionDeniedException("Vous ne participez pas à cet événement"))

		if (!participation.isJoined || participation.role != EEventRole.Organizer) {
			return@suspendTransaction Result.failure(EventActionDeniedException("Seul l'organisateur peut modifier le statut de l'événement"))
		}

		if (status == event.status) {
			return@suspendTransaction Result.failure(EventActionDeniedException("Event déjà ${status.name.lowercase()}"))
		}

		val oldStatus = event.status

		when (status) {
			EEventStatus.Pending -> {
				if (event.owner.id != caller.id) {
					return@suspendTransaction Result.failure(EventActionDeniedException("Seul le propriétaire peut mettre l'événement en attente"))
				}
			}

			EEventStatus.Cancelled -> {
				if (currentStatus == EEventStatus.Now) {
					return@suspendTransaction Result.failure(EventActionDeniedException("Impossible d'annuler un événement en cours"))
				}

				if (currentStatus != EEventStatus.Scheduled) {
					return@suspendTransaction Result.failure(EventActionDeniedException("Seul un événement planifié peut être annulé"))
				}
			}

			EEventStatus.Finished -> {
				if (currentStatus != EEventStatus.Scheduled && currentStatus != EEventStatus.Now) {
					return@suspendTransaction Result.failure(EventActionDeniedException("Seul un événement planifié ou en cours peut être terminé"))
				}
			}

			EEventStatus.Scheduled -> {
				if (event.status !in listOf(EEventStatus.Pending, EEventStatus.Cancelled) ||
					event.startDateTime <= Clock.System.now()) {
					return@suspendTransaction Result.failure(InvalidDateException("Choisissez une date de départ future avant de publier"))
				}
			}
			EEventStatus.Now -> Unit
		}

		event.updateDateTime = Clock.System.now()
		event.status = status
		if (status != EEventStatus.Now) {
			(connection.connection as java.sql.Connection).resetRideTiming(eventId)
		}
		if (status != EEventStatus.Scheduled) {
			event.flush()
			hollybike.api.services.waitlist.Registration.close(connection.connection as java.sql.Connection, eventId)
		}

		if(status != EEventStatus.Pending && oldStatus != EEventStatus.Pending) {
			notificationService.send(event.participants.filter { it.isJoined }.map { it.user }, EventStatusUpdateNotification(event, oldStatus), caller)
		} else if(oldStatus == EEventStatus.Pending && status == EEventStatus.Scheduled) {
			event.flush()
			(connection.connection as java.sql.Connection).pollPublication(eventId)
			notificationService.sendToAssociation(event.association.id.value, NewEventNotification(event), caller, event.sectionId)
		}

		Result.success(Unit)
	}

	fun uploadEventImage(caller: User, eventId: Int, image: ByteArray, imageContentType: String): Result<Event> =
		transaction(db) {
			findEventIfOrganizer(eventId, caller).onFailure { return@transaction Result.failure(it) }.onSuccess { it ->
				try {
					it.image?.let {
						runBlocking { storageService.delete(it) }
					}
				} catch (e: Exception) {
					e.printStackTrace()
				}

				val uuid = UUID.randomUUID().toString()
				val path = "e/$eventId/i-$uuid"

				runBlocking {
					storageService.store(image, path, imageContentType)
				}

				it.image = path

				Result.success(it)
			}
		}

	suspend fun deleteEvent(caller: User, eventId: Int): Result<Unit> = suspendTransaction(db = db) {
		val event = Event.find {
			Events.id eq eventId and eventUserCondition(caller)
		}.firstOrNull() ?: return@suspendTransaction Result.failure(EventNotFoundException("Event $eventId introuvable"))
		val currentStatus = EEventStatus.fromEvent(event)

		if (event.owner.id != caller.id) {
			return@suspendTransaction Result.failure(EventActionDeniedException("Seul le propriétaire peut supprimer l'événement"))
		}
		if (currentStatus == EEventStatus.Now) {
			return@suspendTransaction Result.failure(EventActionDeniedException("Impossible de supprimer un événement en cours"))
		}

		if(event.status == EEventStatus.Pending) {
			notificationService.send(event.participants.map { it.user }.toList(), DeleteEventNotification(event), caller)
		}

		event.image?.let {
			storageService.delete(it)
		}

		EventImage.find { EventImages.event eq event.id }.forEach {
			storageService.delete(it.path)
		}

		Expense.find { Expenses.event eq event.id }.forEach {
			it.proof?.let { proof ->
				storageService.delete(proof)
			}
		}

		// Keep check constraint valid during event deletion:
		// a journey step cannot remain set when event becomes null.
		UsersJourneys.update({ UsersJourneys.event eq event.id }) { stmt ->
			stmt[UsersJourneys.eventJourneyStep] = null
			stmt[UsersJourneys.event] = null
		}

		Result.success(event.delete())
	}
}






