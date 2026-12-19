package hollybike.api.services.journey

import hollybike.api.json
import hollybike.api.repository.Journeys
import hollybike.api.services.storage.StorageService
import hollybike.api.types.journey.GeoJson
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import org.jetbrains.exposed.v1.core.*
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.select
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import org.jetbrains.exposed.v1.jdbc.update
import org.slf4j.LoggerFactory
import java.util.UUID
import kotlin.time.Duration.Companion.hours
import kotlin.time.Duration.Companion.seconds

/** One renderer per application. Thumbnails keep their existing signed PNG contract on both clients. */
internal class JourneyThumbnails(
	private val db: Database,
	private val storage: StorageService,
	private val source: PreviewMapSource?,
) {
	private val log = LoggerFactory.getLogger(JourneyThumbnails::class.java)
	private val renderer = Semaphore(1)

	// A temporary outage must not block a GPX import. Only complete maps get the new cache key.
	suspend fun store(id: Int, track: GeoJson, allowFallback: Boolean): String? = renderer.withPermit {
		val preview = withContext(Dispatchers.Default) { JourneyPreview(track) }
		val mapped = if (source == null) null else try {
			// Limit external I/O, not local rasterization on a busy server.
			withTimeoutOrNull(5.seconds) { source.load(preview.tiles.values) }?.let { data ->
				withContext(Dispatchers.Default) { preview.render(data) }
			}
		} catch (e: CancellationException) {
			throw e
		} catch (e: Exception) {
			log.warn("Basemap unavailable ({})", e.javaClass.simpleName)
			null
		}
		if (mapped == null && !allowFallback) return@withPermit null
		val bytes = mapped ?: withContext(Dispatchers.Default) { preview.render() }
		val prefix = if (mapped == null) "route" else VERSION
		val key = "j/$id/$prefix-${UUID.randomUUID()}"
		storage.store(bytes, key, "image/png")
		key
	}

	// Run after startup, outside request handling. A failed refresh leaves the previous image untouched.
	suspend fun refreshOldPreviews() {
		delay(15.seconds)
		while (currentCoroutineContext().isActive) {
			try {
				refreshBatch()
			} catch (e: CancellationException) {
				throw e
			} catch (e: Exception) {
				log.warn("Preview refresh interrupted ({})", e.javaClass.simpleName)
			}
			delay(1.hours)
		}
	}

	private suspend fun refreshBatch() {
		var afterId = 0
		var failures = 0
		while (currentCoroutineContext().isActive) {
			val rows = transaction(db) {
				Journeys.select(Journeys.id, Journeys.file, Journeys.previewImage).where {
					(Journeys.id greater afterId) and Journeys.file.isNotNull() and
						(Journeys.previewImage.isNull() or (Journeys.previewImage notLike "j/%/$VERSION-%"))
				}.orderBy(Journeys.id).limit(20).toList()
			}
			if (rows.isEmpty()) return
			for (row in rows) {
				val id = row[Journeys.id].value
				afterId = id
				val file = row[Journeys.file] ?: continue
				val previous = row[Journeys.previewImage]
				try {
					val data = storage.retrieve(file) ?: continue
					val track = json.decodeFromString<GeoJson>(data.decodeToString())
					val key = store(id, track, allowFallback = false)
					if (key == null) {
						// Skip a bad region without starving the rest of the library. Back off during outages.
						failures = (failures + 1).coerceAtMost(7)
						delay((1 shl failures).seconds)
						continue
					}
					failures = 0
					// A concurrent upload, delete or another API replica may have won the race.
					val published = transaction(db) {
						Journeys.update({
							(Journeys.id eq id) and (Journeys.file eq file) and (Journeys.previewImage eq previous)
						}) { it[Journeys.previewImage] = key } == 1
					}
					if (!published) storage.delete(key)
					else if (previous?.startsWith("j/$id/") == true && previous != file) storage.delete(previous)
				} catch (e: CancellationException) {
					throw e
				} catch (e: Exception) {
					log.warn("Cannot refresh journey preview ({})", e.javaClass.simpleName)
				}
				delay(2.seconds)
			}
		}
	}

	private companion object {
		const val VERSION = "map-v2"
	}
}
