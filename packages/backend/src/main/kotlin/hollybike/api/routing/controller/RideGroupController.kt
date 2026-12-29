package hollybike.api.routing.controller

import hollybike.api.json
import hollybike.api.plugins.user
import hollybike.api.services.group.*
import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.auth.authenticate
import io.ktor.server.request.receive
import io.ktor.server.request.receiveChannel
import io.ktor.server.response.respond
import io.ktor.server.routing.*
import io.ktor.utils.io.readBuffer
import kotlinx.io.readByteArray
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.jetbrains.exposed.v1.jdbc.Database

fun Application.rideGroupController(db: Database) {
    val store = RideGroupStore(db)
    val board = RideBoardStore(db)
    val coordination = CoordinationStore(db)
    routing {
        authenticate {
            route("/api/events/{eventId}/group") {
                get { call.groupResponse { event, user -> store.group(event, user) } }
                patch {
                    val change = call.receive<GroupChange>()
                    call.groupResponse { event, user -> store.group(event, user, change) }
                }
                get("coordination") { call.groupResponse { event, user -> coordination.load(event, user, null) } }
                patch("coordination") {
                    val bytes = call.receiveChannel().readBuffer(64 * 1024L + 1).readByteArray()
                    if (bytes.size > 64 * 1024) return@patch call.respond(HttpStatusCode.PayloadTooLarge)
                    call.groupResponse { event, user ->
                        coordination.load(event, user, json.decodeFromString<CoordinationChange>(bytes.decodeToString()))
                    }
                }
                get("board") { call.groupResponse { event, user -> board.board(event, user, null) } }
                get("board/plan/{step}/{version}") {
                    val step = call.parameters["step"]?.toIntOrNull() ?: return@get call.respond(HttpStatusCode.BadRequest)
                    val version = call.parameters["version"]?.toIntOrNull() ?: return@get call.respond(HttpStatusCode.BadRequest)
                    call.groupResponse { event, user -> board.track(event, user, step, version) }
                }
                patch("board") {
                    val bytes = call.receiveChannel().readBuffer(MAX_PLAN_BYTES + 1L).readByteArray()
                    if (bytes.size > MAX_PLAN_BYTES) return@patch call.respond(HttpStatusCode.PayloadTooLarge)
                    call.groupResponse { event, user ->
                        board.board(event, user, json.decodeFromString<BoardChange>(bytes.decodeToString()))
                    }
                }
            }
        }
    }
}

private suspend inline fun <reified T : Any> ApplicationCall.groupResponse(crossinline load: (Int, Int) -> T) {
    val event = parameters["eventId"]?.toIntOrNull() ?: return respond(HttpStatusCode.BadRequest)
    response.headers.append(HttpHeaders.CacheControl, "no-store")
    val caller = user.id.value
    val result = try {
        withContext(Dispatchers.IO) { load(event, caller) }
    } catch (_: GroupDenied) {
        return respond(HttpStatusCode.Forbidden)
    } catch (_: GroupConflict) {
        return respond(HttpStatusCode.Conflict)
    } catch (_: IllegalArgumentException) {
        return respond(HttpStatusCode.BadRequest)
    }
    respond(result)
}
