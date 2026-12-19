package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.EventService
import hollybike.api.services.polls.*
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

internal fun Application.pollController(db: Database, events: EventService) {
    val store = PollStore(db, events)
    routing {
        authenticate {
            route("/api/ride-polls") {
                get { call.polls { user, _, _ -> store.list(user) } }
                post { call.polls(true) { user, _, body -> store.create(user, Json.decodeFromString(body)) } }
                get("/{id}") { call.polls { user, id, _ -> store.poll(user, requireNotNull(id)) } }
                post("/{id}") {
                    call.polls(true) { user, id, body ->
                        store.poll(user, requireNotNull(id), Json.decodeFromString<PollChange>(body))
                    }
                }
            }
        }
    }
}

private suspend inline fun <reified T : Any> ApplicationCall.polls(
    write: Boolean = false, crossinline action: (Int, Int?, String) -> T,
) {
    response.headers.append(HttpHeaders.CacheControl, "private, no-store")
    val caller = user.id.value
    val id = parameters["id"]?.toIntOrNull()
    val body = if (write) receiveChannel().readBuffer(16001L).readByteArray() else byteArrayOf()
    if (body.size > 16000) return respond(HttpStatusCode.PayloadTooLarge)
    val result = try {
        withContext(Dispatchers.IO) { action(caller, id, body.decodeToString()) }
    } catch (_: PollDenied) {
        return respond(HttpStatusCode.Forbidden)
    } catch (_: PollConflict) {
        return respond(HttpStatusCode.Conflict)
    } catch (_: IllegalArgumentException) {
        return respond(HttpStatusCode.BadRequest)
    }
    respond(result)
}
