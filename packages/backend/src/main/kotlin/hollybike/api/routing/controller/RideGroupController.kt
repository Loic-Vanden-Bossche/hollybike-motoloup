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
    routing {
        authenticate {
            route("/api/events/{eventId}/group") {
                get { call.groupResponse(store, call.user.id.value, null) }
                patch { call.groupResponse(store, call.user.id.value, call.receive<GroupChange>()) }
            }
        }
    }
}

private suspend fun ApplicationCall.groupResponse(store: RideGroupStore, user: Int, change: GroupChange?) {
    val event = parameters["eventId"]?.toIntOrNull() ?: return respond(HttpStatusCode.BadRequest)
    response.headers.append(HttpHeaders.CacheControl, "no-store")
    val result = try {
        withContext(Dispatchers.IO) { store.group(event, user, change) }
    } catch (_: GroupDenied) {
        return respond(HttpStatusCode.Forbidden)
    } catch (_: GroupConflict) {
        return respond(HttpStatusCode.Conflict)
    } catch (_: IllegalArgumentException) {
        return respond(HttpStatusCode.BadRequest)
    }
    respond(result)
}
