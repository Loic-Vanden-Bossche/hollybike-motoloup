package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.group.GroupConflict
import hollybike.api.services.rider.*
import hollybike.api.services.season.*
import hollybike.api.services.storage.StorageService
import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.auth.authenticate
import io.ktor.server.request.receiveChannel
import io.ktor.server.response.*
import io.ktor.server.routing.*
import io.ktor.utils.io.readBuffer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.io.readByteArray
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database

private val seasonJson = Json { encodeDefaults = true }
private const val FIT_LIMIT = 4 * 1024 * 1024

internal fun Application.seasonController(db: Database, storage: StorageService) {
    val store = RiderStore(db)
    routing {
        authenticate {
            route("/api/season") {
                get { call.season { owner -> page(store.training(owner)) } }
                post {
                    call.season { owner ->
                        val request = limitedBody(3_000_000) ?: return@season
                        page(store.training(owner, Json.decodeFromString<SeasonChange>(request.decodeToString())))
                    }
                }
                get("record") {
                    call.season { owner ->
                        page(store.sportRecord(owner, requireNotNull(request.queryParameters["key"]), storage::retrieve))
                    }
                }
                get("compare") {
                    call.season { owner ->
                        val q = request.queryParameters
                        val first = store.sportRecord(owner, requireNotNull(q["first"]), storage::retrieve)
                        val second = store.sportRecord(owner, requireNotNull(q["second"]), storage::retrieve)
                        page(comparePassages(first, second, q["from"]?.toInt(), q["to"]?.toInt()))
                    }
                }
                get("export") {
                    call.season { owner ->
                        val ride = store.sportRecord(owner, requireNotNull(request.queryParameters["key"]), storage::retrieve)
                        fitFile(ride.fit(), course = false)
                    }
                }
                get("course/{journey}") {
                    call.season { owner ->
                        val route = store.fitCourse(owner, requireNotNull(parameters["journey"]).toInt(), storage::retrieve)
                        fitFile(route, course = true)
                    }
                }
                post("importPreview") {
                    call.season { owner ->
                        val bytes = limitedBody(FIT_LIMIT) ?: return@season
                        page(store.previewFit(owner, SeasonFit.decode(bytes), bytes.fitDigest()))
                    }
                }
                post("import") {
                    call.season { owner ->
                        val bytes = limitedBody(FIT_LIMIT) ?: return@season
                        val params = request.queryParameters
                        page(store.importFit(owner, SeasonFit.decode(bytes), bytes.fitDigest(),
                            requireNotNull(params["revision"]).toInt(), params["replace"]))
                    }
                }
            }
        }
    }
}

private suspend fun ApplicationCall.limitedBody(limit: Int): ByteArray? {
    val bytes = receiveChannel().readBuffer(limit + 1L).readByteArray()
    if (bytes.size <= limit) return bytes
    respond(HttpStatusCode.PayloadTooLarge)
    return null
}

private suspend inline fun <reified T : Any> ApplicationCall.page(data: T) {
    respondText(seasonJson.encodeToString(data), ContentType.Application.Json)
}

private suspend fun ApplicationCall.fitFile(activity: FitActivity, course: Boolean) {
    val type = if (course) "course" else "activity"
    response.header(HttpHeaders.ContentDisposition, "attachment; filename=hollybike-$type.fit")
    respondBytes(SeasonFit.encode(activity, course), ContentType.Application.OctetStream)
}

private suspend fun ApplicationCall.season(action: suspend ApplicationCall.(Int) -> Unit) {
    response.header(HttpHeaders.CacheControl, "private, no-store")
    val owner = user.id.value
    try {
        withContext(Dispatchers.IO) { action(owner) }
    } catch (_: RiderDenied) {
        respond(HttpStatusCode.Forbidden)
    } catch (_: PersonalRideMissing) {
        respond(HttpStatusCode.NotFound)
    } catch (_: PersonalRideConflict) {
        respond(HttpStatusCode.Conflict)
    } catch (_: GroupConflict) {
        respond(HttpStatusCode.Conflict)
    } catch (_: IllegalArgumentException) {
        respond(HttpStatusCode.BadRequest)
    }
}
