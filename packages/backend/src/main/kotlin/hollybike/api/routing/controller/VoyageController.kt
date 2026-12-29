package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.group.GroupConflict
import hollybike.api.services.group.GroupDenied
import hollybike.api.services.storage.StorageService
import hollybike.api.services.trip.TripConflict
import hollybike.api.services.trip.TripDenied
import hollybike.api.services.voyage.*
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

private val voyageJson = Json { encodeDefaults = true }

internal fun Application.voyageController(db: Database, storage: StorageService) {
    val store = VoyageStore(db)
    routing {
        authenticate {
            post("/api/voyage/split") {
                call.voyage {
                    val bytes = receiveChannel().readBuffer(3000001L).readByteArray()
                    if (bytes.size > 3000000) return@voyage respond(HttpStatusCode.PayloadTooLarge)
                    travelResult(Json.decodeFromString<Split>(bytes.decodeToString()).distribute())
                }
            }
            route("/api/events/{eventId}/voyage") {
                get { call.voyage { travelResult(store.view(eventNumber(), it)) } }
                post {
                    call.voyage { user ->
                        val bytes = receiveChannel().readBuffer(128001L).readByteArray()
                        if (bytes.size > 128000) return@voyage respond(HttpStatusCode.PayloadTooLarge)
                        val command = Json.decodeFromString<VoyageChange>(bytes.decodeToString())
                        val event = eventNumber()
                        when (command.action) {
                            "clock" -> travelResult(store.clock(event, user, command))
                            "template" -> travelResult(store.template(event, user, command))
                            "split", "applySplit" -> {
                                val result = store.split(event, user, command, storage::retrieve)
                                if (command.action == "split") travelResult(result.first)
                                else travelResult(store.change(event, user, command, result))
                            }
                            else -> travelResult(store.change(event, user, command))
                        }
                    }
                }
            }
        }
    }
}

private fun ApplicationCall.eventNumber() = requireNotNull(parameters["eventId"]?.toIntOrNull())

private suspend inline fun <reified T : Any> ApplicationCall.travelResult(result: T) {
    respondText(voyageJson.encodeToString(result), ContentType.Application.Json)
}

private suspend fun ApplicationCall.voyage(action: suspend ApplicationCall.(Int) -> Unit) {
    response.header(HttpHeaders.CacheControl, "private, no-store")
    val caller = user.id.value
    try {
        withContext(Dispatchers.IO) { action(caller) }
    } catch (_: TripDenied) {
        respond(HttpStatusCode.Forbidden)
    } catch (_: GroupDenied) {
        respond(HttpStatusCode.Forbidden)
    } catch (_: GroupConflict) {
        respond(HttpStatusCode.Conflict)
    } catch (_: TripConflict) {
        respond(HttpStatusCode.Conflict)
    } catch (_: IllegalArgumentException) {
        respond(HttpStatusCode.BadRequest)
    }
}
