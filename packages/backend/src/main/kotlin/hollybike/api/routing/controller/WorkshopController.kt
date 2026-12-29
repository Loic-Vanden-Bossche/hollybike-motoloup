package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.group.GroupConflict
import hollybike.api.services.group.GroupDenied
import hollybike.api.services.storage.StorageService
import hollybike.api.services.workshop.WorkshopChange
import hollybike.api.services.workshop.WorkshopStore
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

internal fun Application.workshopController(db: Database, storage: StorageService) {
    val store = WorkshopStore(db, storage)
    routing {
        authenticate {
            route("/api/events/{eventId}/workshop") {
                get {
                    call.workshop { event, user ->
                        respond(store.view(event, user))
                    }
                }
                post {
                    val bytes = call.receiveChannel().readBuffer(2900001L).readByteArray()
                    if (bytes.size > 2900000) return@post call.respond(HttpStatusCode.PayloadTooLarge)
                    call.workshop { event, user ->
                        val change = Json.decodeFromString<WorkshopChange>(bytes.decodeToString())
                        if (change.action == "simulate") respond(store.simulate(event, user, change))
                        else respond(store.change(event, user, change))
                    }
                }
                get("media/{note}") {
                    call.workshop { event, user ->
                        val (type, bytes) = store.media(event, user, requireNotNull(parameters["note"]?.toIntOrNull()))
                        response.header("X-Content-Type-Options", "nosniff")
                        respondBytes(bytes, ContentType.parse(type))
                    }
                }
                get("{step}/gpx") {
                    call.workshop { event, user ->
                        val step = requireNotNull(parameters["step"]?.toIntOrNull())
                        val version = requireNotNull(request.queryParameters["version"]?.toIntOrNull())
                        val bytes = store.gpx(event, user, step, version)
                        response.header(HttpHeaders.ContentDisposition, "attachment; filename=etape-$step-v$version.gpx")
                        respondBytes(bytes, ContentType.parse("application/gpx+xml"))
                    }
                }
            }
        }
    }
}

private suspend fun ApplicationCall.workshop(block: suspend ApplicationCall.(Int, Int) -> Unit) {
    val event = parameters["eventId"]?.toIntOrNull() ?: return respond(HttpStatusCode.BadRequest)
    val member = user.id.value
    response.header(HttpHeaders.CacheControl, "private, no-store")
    try {
        withContext(Dispatchers.IO) { block(event, member) }
    } catch (_: GroupDenied) {
        respond(HttpStatusCode.Forbidden)
    } catch (_: GroupConflict) {
        respond(HttpStatusCode.Conflict)
    } catch (_: IllegalArgumentException) {
        respond(HttpStatusCode.BadRequest)
    }
}
