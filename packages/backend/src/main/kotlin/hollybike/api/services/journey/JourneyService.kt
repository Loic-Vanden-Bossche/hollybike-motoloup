/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.services.journey

import hollybike.api.exceptions.AssociationNotFound
import hollybike.api.exceptions.NotAllowedException
import hollybike.api.repository.*
import hollybike.api.services.group.invalidateRidePlans
import hollybike.api.services.AssociationService
import hollybike.api.services.storage.StorageService
import hollybike.api.types.journey.*
import hollybike.api.types.user.EUserScope
import hollybike.api.utils.search.Filter
import hollybike.api.utils.search.FilterMode
import hollybike.api.utils.search.SearchParam
import hollybike.api.utils.search.applyParam
import kotlin.time.Clock
import kotlinx.coroutines.CancellationException
import org.jetbrains.exposed.v1.dao.load
import org.jetbrains.exposed.v1.dao.with
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.core.innerJoin
import org.jetbrains.exposed.v1.core.eq
import org.jetbrains.exposed.v1.jdbc.select
import org.jetbrains.exposed.v1.jdbc.selectAll
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import org.slf4j.LoggerFactory

class JourneyService(
	private val db: Database,
	private val associationService: AssociationService,
	private val storageService: StorageService,
	enableMaps: Boolean = true,
) {
	private val log = LoggerFactory.getLogger(JourneyService::class.java)
	private val thumbnails = JourneyThumbnails(db, storageService, if (enableMaps) PreviewMapSource() else null)

	internal suspend fun refreshOldPreviews() = thumbnails.refreshOldPreviews()

	private fun authorizeGet(caller: User, target: Journey): Boolean = when (caller.scope) {
		EUserScope.Root -> true
		EUserScope.Admin -> caller.association.id == target.association.id
		EUserScope.User -> caller.association.id == target.association.id
	}

	private infix fun Journey?.getIfAllowed(caller: User): Journey? =
		if (this != null && authorizeGet(caller, this)) this else null

	private fun authorizeAdd(caller: User, new: TNewJourney): Boolean = when (caller.scope) {
		EUserScope.Root -> true
		EUserScope.Admin -> new.association == null || caller.association.id.value == new.association
		EUserScope.User -> new.association == null || caller.association.id.value == new.association
	}

	private fun authorizeEdit(caller: User, target: Journey): Boolean = when (caller.scope) {
		EUserScope.Root -> true
		EUserScope.Admin -> caller.association.id == target.association.id
		EUserScope.User -> caller.id == target.creator.id
	}

	fun getAll(caller: User, searchParam: SearchParam): List<Journey> {
		val param = searchParam.copy(filter = searchParam.filter.toMutableList())
		if (caller.scope not EUserScope.Root) {
			param.filter.add(Filter(Associations.id, caller.association.id.value.toString(), FilterMode.EQUAL))
		}
		return transaction(db) {
			Journey.wrapRows(
				Journeys
					.innerJoin(Associations, { Journeys.association }, { Associations.id })
					.innerJoin(Users, { Journeys.creator }, { Users.id })
					.selectAll()
					.applyParam(param)
			).with(Journey::association, Journey::creator, Journey::start, Journey::end, Journey::destination).toList()
		}
	}

	fun getAllCount(caller: User, searchParam: SearchParam): Long {
		val param = searchParam.copy(filter = searchParam.filter.toMutableList())
		if (caller.scope not EUserScope.Root) {
			param.filter.add(Filter(Associations.id, caller.association.id.value.toString(), FilterMode.EQUAL))
		}
		return transaction(db) {
			Journey.wrapRows(
				Journeys
					.innerJoin(Associations, { Journeys.association }, { Associations.id })
					.innerJoin(Users, { Journeys.creator }, { Users.id })
					.selectAll()
					.applyParam(param, false)
			).count()
		}
	}

	fun getById(caller: User, id: Int): Journey? = transaction(db) {
		Journey.findById(id)
			?.load(Journey::creator, Journey::association, Journey::start, Journey::end, Journey::destination) getIfAllowed caller
	}

	fun createJourney(caller: User, new: TNewJourney): Result<Journey> {
		if (!authorizeAdd(caller, new)) {
			return Result.failure(NotAllowedException())
		}

		val association = new.association?.let {
			associationService.getById(caller, it) ?: run {
				return Result.failure(AssociationNotFound(""))
			}
		} ?: caller.association

		val journey = transaction(db) {
			Journey.new {
				this.name = new.name
				this.association = association
				this.creator = caller
				this.createdAt = Clock.System.now()
			}.load(Journey::creator, Journey::association, Journey::start, Journey::end, Journey::destination)
		}

		return Result.success(journey)
	}

	suspend fun uploadFile(
		caller: User,
		journey: Journey,
		geoJson: GeoJson,
		fileContentType: String,
	): Result<String> {
		if (!authorizeEdit(caller, journey)) {
			return Result.failure(NotAllowedException())
		}

		val path = "j/${journey.id}/f"

		val image = try {
			thumbnails.store(journey.id.value, geoJson, allowFallback = true)
		} catch (e: CancellationException) {
			throw e
		} catch (e: Exception) {
			log.warn("Cannot save journey preview ({})", e.javaClass.simpleName)
			null
		}

		// Avoid exposing a new GPX under the old path while we wait for the basemap.
		storageService.store(geoJson.toJson().toByteArray(), path, fileContentType)
		val previous = transaction(db) {
			val old = Journeys.select(Journeys.previewImage).where { Journeys.id eq journey.id }
				.forUpdate().single()[Journeys.previewImage]
			(connection.connection as java.sql.Connection).invalidateRidePlans(journey = journey.id.value)
			journey.file = path
			journey.previewImage = image
			journey.totalDistance = geoJson.totalDistance.toInt()
			journey.minElevation = geoJson.minMaxAltitude?.first?.round(2)
			journey.maxElevation = geoJson.minMaxAltitude?.second?.round(2)
			journey.totalElevationGain = geoJson.totalHeightDifference.first.round(2)
			journey.totalElevationLoss = geoJson.totalHeightDifference.second.round(2)
			old
		}
		if (previous != null) {
			try {
				thumbnails.delete(journey.id.value, previous)
			} catch (e: CancellationException) {
				throw e
			} catch (e: Exception) {
				log.warn("Cannot remove replaced journey preview ({})", e.javaClass.simpleName)
			}
		}

		return Result.success(path)
	}

	suspend fun deleteJourney(caller: User, target: Journey): Boolean {
		if (!authorizeEdit(caller, target)) {
			return false
		}
		val files = transaction(db) {
			if (EventJourneyStep.count(EventJourneySteps.journey eq target.id) > 0) return@transaction null
			val row = Journeys.select(Journeys.file, Journeys.previewImage).where { Journeys.id eq target.id }
				.forUpdate().single()
			val paths = listOfNotNull(row[Journeys.file]) + JourneyPreviewKeys.all(target.id.value, row[Journeys.previewImage])
			target.delete()
			paths
		} ?: return false
		files.forEach { storageService.delete(it) }
		return true
	}

	fun setJourneyStartPosition(journey: Journey, start: Position): Journey {
		transaction(db) {
			journey.start = start
		}
		return journey
	}

	fun setJourneyEndPosition(journey: Journey, end: Position): Journey {
		transaction(db) {
			journey.end = end
		}
		return journey
	}

	fun setJourneyDestinationPosition(journey: Journey, destination: Position): Journey {
		transaction(db) {
			journey.destination = destination
		}
		return journey
	}
}
