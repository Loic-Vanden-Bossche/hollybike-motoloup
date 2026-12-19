/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.repository

import hollybike.api.types.event.participation.EEventRole
import hollybike.api.utils.search.Mapper
import kotlin.time.Clock
import org.jetbrains.exposed.v1.dao.IntEntity
import org.jetbrains.exposed.v1.dao.IntEntityClass
import org.jetbrains.exposed.v1.core.dao.id.EntityID
import org.jetbrains.exposed.v1.core.dao.id.IntIdTable
import org.jetbrains.exposed.v1.datetime.timestamp

class EventParticipation(id: EntityID<Int>) : IntEntity(id) {
	var user by User referencedOn EventParticipations.user
	var event by Event referencedOn EventParticipations.event
	var role by EventParticipations.role.transform({ it.value }, { EEventRole[it] })
	var isJoined by EventParticipations.isJoined
	var isImagesPublic by EventParticipations.isImagesPublic
	var filmPhotos by EventParticipations.filmPhotos
	var filmTrack by EventParticipations.filmTrack
	var filmCredit by EventParticipations.filmCredit

	fun clearFilmConsent() {
		filmPhotos = false
		filmTrack = false
		filmCredit = false
	}
	var joinedDateTime by EventParticipations.joinedDateTime
	var leftDateTime by EventParticipations.leftDateTime
	var journey by UserJourney optionalReferencedOn EventParticipations.journey

	val recordedPositions by UserEventPosition referrersOn UsersEventsPositions.participation
	val stepJourneys by EventParticipationStepJourney referrersOn EventParticipationStepJourneys.participation

	val hasRecordedPositions: Boolean
		get() = recordedPositions.count() >= 2

	companion object : IntEntityClass<EventParticipation>(EventParticipations)
}

object EventParticipations : IntIdTable("event_participations", "id_participation") {
	val user = reference("user", Users)
	val event = reference("event", Events)
	val role = integer("role")
	val isImagesPublic = bool("is_images_public").default(true)
	val filmPhotos = bool("film_photos").default(false)
	val filmTrack = bool("film_track").default(false)
	val filmCredit = bool("film_credit").default(false)
	val isJoined = bool("is_joined").default(true)
	val joinedDateTime = timestamp("joined_date_time").clientDefault { Clock.System.now() }
	val leftDateTime = timestamp("left_date_time").nullable()
	val journey = reference("journey", UsersJourneys).nullable().default(null)
}

val eventParticipationMapper: Mapper = mapOf(
	"joined_date_time" to EventParticipations.joinedDateTime,
)





