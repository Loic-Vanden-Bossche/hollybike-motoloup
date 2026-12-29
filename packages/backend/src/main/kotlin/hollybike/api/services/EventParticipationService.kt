/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.services

import org.jetbrains.exposed.v1.jdbc.*
import hollybike.api.exceptions.AlreadyParticipatingToEventException
import hollybike.api.exceptions.EventActionDeniedException
import hollybike.api.exceptions.EventNotFoundException
import hollybike.api.exceptions.NotParticipatingToEventException
import hollybike.api.repository.*
import hollybike.api.services.group.RideSeats
import hollybike.api.services.group.leaveCoordination
import hollybike.api.services.waitlist.Registration
import hollybike.api.services.waitlist.WaitConflict
import java.sql.Connection
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.user.EUserStatus
import hollybike.api.types.event.participation.EEventRole
import hollybike.api.types.websocket.AddedToEventNotification
import hollybike.api.types.websocket.RemovedFromEventNotification
import hollybike.api.utils.search.SearchParam
import hollybike.api.utils.search.Sort
import hollybike.api.utils.search.applyParam
import io.ktor.server.application.*
import kotlin.time.Clock
import org.jetbrains.exposed.v1.dao.load
import org.jetbrains.exposed.v1.dao.with
import org.jetbrains.exposed.v1.core.*
import org.jetbrains.exposed.v1.core.eq
import org.jetbrains.exposed.v1.jdbc.transactions.suspendTransaction
import org.jetbrains.exposed.v1.jdbc.transactions.transaction

class EventParticipationService(
	private val db: Database,
	private val eventService: EventService,
	private val notificationService: NotificationService
) {
	suspend fun handleEventExceptions(exception: Throwable, call: ApplicationCall) =
		eventService.handleEventExceptions(exception, call)

	private fun eventParticipationUserEventCondition(caller: User, eventId: Int): Op<Boolean> =
		EventParticipations.run {
			(user eq caller.id) and eventParticipationCondition(eventId)
		}

	private fun eventParticipationCondition(eventId: Int): Op<Boolean> = EventParticipations.run {
		(this.event eq eventId) and (isJoined eq true)
	}

	private fun eventCandidatesQuery(
		caller: User,
		event: Event,
		searchParam: SearchParam,
		withPagination: Boolean = true
	): Query {
		val eventId = event.id.value
		return Users
			.leftJoin(
				EventParticipations,
				{ Users.id },
				{ user },
				{ (EventParticipations.event eq eventId) and (EventParticipations.isJoined eq true) })
			.leftJoin(
				Events,
				{ EventParticipations.event },
				{ Events.id },
			)
			.selectAll()
			.applyParam(searchParam, withPagination)
			.andWhere { (Users.association eq event.association.id) and (Users.status eq EUserStatus.Enabled.value) and (Users.id neq caller.id) }
	}

	private fun findEvent(caller: User, eventId: Int): Event? {
		return Event.find {
			Events.id eq eventId and eventService.eventUserCondition(caller)
		}.firstOrNull()
	}

	fun getParticipationCandidates(
		caller: User,
		eventId: Int,
		searchParam: SearchParam
	): Result<List<Pair<User, EventParticipation?>>> = transaction(db) {
		val event = findEvent(caller, eventId)
			?: return@transaction Result.failure(EventNotFoundException("Event $eventId introuvable"))

		val query = eventCandidatesQuery(caller, event, searchParam)

		Result.success(
			query.map { row ->
				User.wrapRow(row) to row.getOrNull(EventParticipations.id)?.let {
					EventParticipation.wrapRow(row).load(EventParticipation::event, Event::owner)
				}
			}.toList()
		)
	}

	fun countParticipationCandidates(
		caller: User,
		eventId: Int,
		searchParam: SearchParam
	): Result<Long> = transaction(db) {
		val event = findEvent(caller, eventId)
			?: return@transaction Result.failure(EventNotFoundException("Event $eventId introuvable"))

		val query = eventCandidatesQuery(caller, event, searchParam, false)

		Result.success(query.count())
	}

	fun getEventParticipations(caller: User, eventId: Int, searchParam: SearchParam): Result<List<EventParticipation>> =
		transaction(db) {
			findEvent(caller, eventId)
				?: return@transaction Result.failure(EventNotFoundException("Event $eventId introuvable"))

			Result.success(
				EventParticipation.wrapRows(
					EventParticipations
						.innerJoin(Events, { this.event }, { Events.id })
						.innerJoin(Users, { EventParticipations.user }, { Users.id} )
						.selectAll()
						.applyParam(searchParam)
						.andWhere { eventService.eventUserCondition(caller) and eventParticipationCondition(eventId) }
				).with(EventParticipation::user, EventParticipation::journey).toList()
			)
		}

	fun getEventParticipationsCount(caller: User, eventId: Int, searchParam: SearchParam): Result<Long> =
		transaction(db) {
			findEvent(caller, eventId)
				?: return@transaction Result.failure(EventNotFoundException("Event $eventId introuvable"))

			Result.success(
				EventParticipations
					.innerJoin(Events, { this.event }, { Events.id })
					.innerJoin(Users, { EventParticipations.user }, { Users.id} )
					.selectAll()
					.applyParam(searchParam, false)
					.andWhere { eventService.eventUserCondition(caller) and eventParticipationCondition(eventId) }
					.count()
			)
		}

	fun participateEvent(caller: User, eventId: Int, pilot: Int? = null, offer: Int? = null): Result<EventParticipation> = transaction(db) {
		val seats = Registration.lock(connection.connection as Connection, eventId)
			?: return@transaction Result.failure(EventNotFoundException("Event $eventId introuvable"))
		val event = findEvent(caller, eventId)
			?: return@transaction Result.failure(EventNotFoundException("Event $eventId introuvable"))

		val previous = EventParticipation.find {
			(EventParticipations.user eq caller.id) and (EventParticipations.event eq eventId)
		}.with(EventParticipation::user, EventParticipation::journey).firstOrNull()
		if (previous?.isJoined == true) {
			return@transaction Result.failure(AlreadyParticipatingToEventException("Vous participez déjà à cet événement"))
		}
		if (EEventStatus.fromEvent(event) !in listOf(EEventStatus.Scheduled, EEventStatus.Now)) {
			return@transaction Result.failure(EventActionDeniedException("Les inscriptions sont fermées"))
		}
		val driver = try {
			seats.admit(caller.id.value, pilot, offer)
		} catch (e: WaitConflict) {
			return@transaction Result.failure(e)
		}
		val joined = previous?.apply {
			isJoined = true
			leftDateTime = null
			joinedDateTime = Clock.System.now()
		} ?: EventParticipation.new {
			user = caller
			this.event = event
			role = EEventRole.Member
		}.load(EventParticipation::user, EventParticipation::journey)
		if (driver != null) {
			joined.flush()
			seats.pair(joined.id.value, driver)
		}
		Result.success(joined)
	}

	suspend fun removeUserFromEvent(caller: User, eventId: Int, userId: Int): Result<Unit> = suspendTransaction(db = db) {
		val seats = Registration.lock(connection.connection as Connection, eventId)
			?: return@suspendTransaction Result.failure(EventNotFoundException("Event $eventId introuvable"))
		val event = findEvent(caller, eventId)
			?: return@suspendTransaction Result.failure(EventNotFoundException("Event $eventId introuvable"))

		if (caller.id.value == userId) {
			return@suspendTransaction Result.failure(EventActionDeniedException("Vous ne pouvez pas vous retirer de l'événement"))
		}

		if (event.owner.id.value == userId) {
			return@suspendTransaction Result.failure(EventActionDeniedException("Vous ne pouvez pas retirer le propriétaire de l'événement"))
		}

		val participation = EventParticipation.find {
			eventParticipationUserEventCondition(caller, eventId)
		}.firstOrNull()

		if (participation == null) {
			return@suspendTransaction Result.failure(NotParticipatingToEventException("Vous ne participez pas à cet événement"))
		}

		if (participation.role != EEventRole.Organizer) {
			return@suspendTransaction Result.failure(EventActionDeniedException("Seul un organisateur peut retirer un participant"))
		}

		val user = User.findById(userId)
			?: return@suspendTransaction Result.failure(EventNotFoundException("User $userId introuvable"))

		val userParticipation = EventParticipation.find {
			eventParticipationUserEventCondition(user, eventId)
		}.firstOrNull()

		if (userParticipation == null) {
			return@suspendTransaction Result.failure(NotParticipatingToEventException("L'utilisateur ne participe pas à cet événement"))
		}

		userParticipation.isJoined = false
		userParticipation.leftDateTime = Clock.System.now()
		userParticipation.flush()
		(connection.connection as Connection).leaveCoordination(eventId, userId, userParticipation.id.value)
		RideSeats.forget(userParticipation.id.value)
		seats.reconcile()

		notificationService.send(user, RemovedFromEventNotification(event.id.value, event.name))

		Result.success(Unit)
	}

	suspend fun addParticipantsToEvent(
		caller: User,
		eventId: Int,
		userIds: List<Int>
	): Result<List<EventParticipation>> = suspendTransaction(db = db) {
		val seats = Registration.lock(connection.connection as Connection, eventId)
			?: return@suspendTransaction Result.failure(EventNotFoundException("Event $eventId introuvable"))
		val event = findEvent(caller, eventId)
			?: return@suspendTransaction Result.failure(EventNotFoundException("Event $eventId introuvable"))

		val participation = EventParticipation.find {
			eventParticipationUserEventCondition(caller, eventId)
		}.firstOrNull()

		if (participation == null) {
			return@suspendTransaction Result.failure(NotParticipatingToEventException("Vous ne participez pas à cet événement"))
		}

		if (participation.role != EEventRole.Organizer) {
			return@suspendTransaction Result.failure(EventActionDeniedException("Seul l'organisateur peut ajouter des participants"))
		}

		if (EEventStatus.fromEvent(event) in listOf(EEventStatus.Cancelled, EEventStatus.Finished)) {
			return@suspendTransaction Result.failure(EventActionDeniedException("Les inscriptions sont fermées"))
		}
		val users = User.find {
			(Users.id inList userIds) and (Users.association eq event.association.id) and
				(Users.status eq EUserStatus.Enabled.value)
		}.toList()
		if (users.size != userIds.distinct().size) {
			return@suspendTransaction Result.failure(EventActionDeniedException("Membre indisponible pour cette association"))
		}
		if (EventParticipation.count((EventParticipations.event eq eventId) and
				(EventParticipations.user inList userIds) and (EventParticipations.isJoined eq true)) > 0) {
			return@suspendTransaction Result.failure(AlreadyParticipatingToEventException("Un membre est déjà inscrit"))
		}
		if (!seats.mayAdd(users.map { it.id.value })) {
			return@suspendTransaction Result.failure(WaitConflict("Capacité insuffisante ou membre déjà en attente. Gérez la liste d’attente."))
		}
		if (event.status != EEventStatus.Pending) {
			notificationService.send(users, AddedToEventNotification(event.id.value, event.name), caller)
		}

		Result.success(
			users.map { user ->
				val userParticipation = EventParticipation.find {
					(EventParticipations.user eq user.id) and (EventParticipations.event eq eventId)
				}.with(EventParticipation::user, EventParticipation::journey).firstOrNull()

				if (userParticipation == null) {
					EventParticipation.new {
						this.user = user
						this.event = event
						role = EEventRole.Member
					}.load(EventParticipation::user, EventParticipation::journey)
				} else if (userParticipation.isJoined.not()) {
					userParticipation.isJoined = true
					userParticipation.leftDateTime = null
					userParticipation.joinedDateTime = Clock.System.now()

					userParticipation
				} else {
					return@suspendTransaction Result.failure(AlreadyParticipatingToEventException("L'utilisateur ${user.id} participe déjà à cet événement"))
				}
			}
		)
	}

	fun updateUserImageVisibility(
		caller: User,
		eventId: Int,
		isImagesPublic: Boolean
	): Result<EventParticipation> = transaction(db) {
		findEvent(caller, eventId)
			?: return@transaction Result.failure(EventNotFoundException("Event $eventId introuvable"))

		val participation = EventParticipation.find {
			eventParticipationUserEventCondition(caller, eventId)
		}.with(EventParticipation::user, EventParticipation::journey).firstOrNull()

		if (participation == null) {
			return@transaction Result.failure(NotParticipatingToEventException("Vous ne participez pas à cet événement"))
		}

		participation.isImagesPublic = isImagesPublic

		Result.success(participation)
	}

	fun leaveEvent(caller: User, eventId: Int): Result<Unit> = transaction(db) {
		val seats = Registration.lock(connection.connection as Connection, eventId)
			?: return@transaction Result.failure(EventNotFoundException("Event $eventId introuvable"))
		val event = findEvent(caller, eventId)
			?: return@transaction Result.failure(EventNotFoundException("Event $eventId introuvable"))

		if (event.owner.id == caller.id) {
			return@transaction Result.failure(EventActionDeniedException("Le propriétaire ne peut pas quitter l'événement"))
		}

		val participation = EventParticipation.find {
			eventParticipationUserEventCondition(caller, eventId)
		}.firstOrNull()

		if (participation == null) {
			return@transaction Result.failure(NotParticipatingToEventException("Vous ne participez pas à cet événement"))
		}

		participation.isJoined = false
		participation.leftDateTime = Clock.System.now()
		participation.flush()
		(connection.connection as Connection).leaveCoordination(eventId, caller.id.value, participation.id.value)
		RideSeats.forget(participation.id.value)
		seats.reconcile()

		Result.success(Unit)
	}

	fun promoteParticipant(caller: User, eventId: Int, userId: Int): Result<EventParticipation> {
		if (caller.id.value == userId) {
			return Result.failure(EventActionDeniedException("Vous ne pouvez pas vous promouvoir"))
		}

		return transaction(db) {
			findEvent(caller, eventId)
				?: return@transaction Result.failure(EventNotFoundException("Event $eventId introuvable"))

			EventParticipation.find {
				eventParticipationUserEventCondition(caller, eventId)
			}.firstOrNull()?.apply {
				if (role != EEventRole.Organizer) {
					return@transaction Result.failure(EventActionDeniedException("Seul l'organisateur peut promouvoir un participant"))
				}
			}
				?: return@transaction Result.failure(NotParticipatingToEventException("Vous ne participez pas à cet événement"))

			val user = User.find { (Users.id eq userId) and (Users.association eq caller.association.id) }.firstOrNull()
				?: return@transaction Result.failure(EventNotFoundException("User $userId introuvable"))

			Result.success(
				EventParticipation.find {
					eventParticipationUserEventCondition(user, eventId)
				}.with(EventParticipation::user, EventParticipation::journey).firstOrNull()?.apply {
					if (role == EEventRole.Member) {
						role = EEventRole.Organizer
					} else {
						return@transaction Result.failure(EventActionDeniedException("Seul un membre peut être promu"))
					}
				}
					?: return@transaction Result.failure(NotParticipatingToEventException("L'utilisateur ne participe pas à cet événement"))
			)
		}
	}

	fun demoteParticipant(caller: User, eventId: Int, userId: Int): Result<EventParticipation> {
		if (caller.id.value == userId) {
			return Result.failure(EventActionDeniedException("Vous ne pouvez pas vous rétrograder"))
		}

		return transaction(db) {
			findEvent(caller, eventId)
				?: return@transaction Result.failure(EventNotFoundException("Event $eventId introuvable"))

			EventParticipation.find {
				eventParticipationUserEventCondition(caller, eventId)
			}.firstOrNull()?.apply {
				if (role != EEventRole.Organizer) {
					return@transaction Result.failure(EventActionDeniedException("Seul l'organisateur peut rétrograder un participant"))
				}
			}
				?: return@transaction Result.failure(NotParticipatingToEventException("Vous ne participez pas à cet événement"))

			val user = User.find { (Users.id eq userId) and (Users.association eq caller.association.id) }.firstOrNull()
				?: return@transaction Result.failure(EventNotFoundException("User $userId introuvable"))

			Result.success(
				EventParticipation.find {
					eventParticipationUserEventCondition(user, eventId)
				}.with(EventParticipation::user, EventParticipation::journey).firstOrNull()?.apply {
					if (role == EEventRole.Organizer) {
						role = EEventRole.Member
					} else {
						return@transaction Result.failure(EventActionDeniedException("Seul un organisateur peut être rétrogradé"))
					}
				}
					?: return@transaction Result.failure(NotParticipatingToEventException("L'utilisateur ne participe pas à cet événement"))
			)
		}
	}

	fun getParticipationsPreview(caller: User, eventId: Int): Result<Pair<List<EventParticipation>, Long>> {
		val searchParam = SearchParam(
			sort = listOf(Sort(EventParticipations.joinedDateTime, SortOrder.ASC)),
			query = null,
			filter = mutableListOf(),
			page = 0,
			perPage = 5,
			mapper = emptyMap()
		)

		val participations = getEventParticipations(caller, eventId, searchParam)
			.getOrElse { return Result.failure(it) }

		val participationCount = getEventParticipationsCount(caller, eventId, searchParam)
			.getOrElse { return Result.failure(it) }

		return Result.success(participations to participationCount)
	}

	fun getParticipation(caller: User, eventId: Int): Result<EventParticipation> = transaction(db) {
		findEvent(caller, eventId)
			?: return@transaction Result.failure(EventNotFoundException("Event $eventId introuvable"))

		EventParticipation.find {
			eventParticipationUserEventCondition(caller, eventId)
		}.with(EventParticipation::user, EventParticipation::journey).firstOrNull()
			?.let { Result.success(it) }
			?: Result.failure(NotParticipatingToEventException("Vous ne participez pas à cet événement"))
	}
}





