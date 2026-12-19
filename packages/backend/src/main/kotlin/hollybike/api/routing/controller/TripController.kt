package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.trip.*
import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.auth.authenticate
import io.ktor.server.request.receiveChannel
import io.ktor.server.response.respond
import io.ktor.server.routing.*
import io.ktor.utils.io.readBuffer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.io.readByteArray
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database

internal fun Application.tripController(db: Database) {
    val store = TripStore(db)
    routing {
        authenticate {
            route("/api/events/{eventId}/trip") {
                get { call.trip(store) }
                post {
                    val bytes = call.receiveChannel().readBuffer(256001L).readByteArray()
                    if (bytes.size > 256000) return@post call.respond(HttpStatusCode.PayloadTooLarge)
                    call.trip(store, bytes)
                }
            }
        }
    }
}

private suspend fun ApplicationCall.trip(store: TripStore, body: ByteArray? = null) {
    val event = parameters["eventId"]?.toIntOrNull() ?: return respond(HttpStatusCode.BadRequest)
    val caller = user.id.value
    response.headers.append(HttpHeaders.CacheControl, "private, no-store")
    val result = try {
        withContext(Dispatchers.IO) {
            store.plan(event, caller, body?.let { Json.decodeFromString<TripChange>(it.decodeToString()) })
        }
    } catch (_: TripDenied) {
        return respond(HttpStatusCode.Forbidden)
    } catch (_: TripConflict) {
        return respond(HttpStatusCode.Conflict)
    } catch (_: IllegalArgumentException) {
        return respond(HttpStatusCode.BadRequest)
    }
    respond(result)
}
