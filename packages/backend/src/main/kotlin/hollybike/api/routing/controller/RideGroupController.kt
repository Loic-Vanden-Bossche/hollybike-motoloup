package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.group.*
import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.auth.authenticate
import io.ktor.server.request.receive
import io.ktor.server.response.respond
import io.ktor.server.routing.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.jetbrains.exposed.v1.jdbc.Database

fun Application.rideGroupController(db: Database) {
    val store = RideGroupStore(db)
    val board = RideBoardStore(db)
    routing {
        authenticate {
            route("/api/events/{eventId}/group") {
                get { call.groupResponse { event, user -> store.group(event, user) } }
                patch {
                    val change = call.receive<GroupChange>()
                    call.groupResponse { event, user -> store.group(event, user, change) }
                }
                get("board") { call.groupResponse { event, user -> board.board(event, user, null) } }
                patch("board") {
                    val change = call.receive<BoardChange>()
                    call.groupResponse { event, user -> board.board(event, user, change) }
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
