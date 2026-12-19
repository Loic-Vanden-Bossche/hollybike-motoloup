package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.NotificationService
import hollybike.api.services.waitlist.*
import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.auth.authenticate
import io.ktor.server.request.receive
import io.ktor.server.response.respond
import io.ktor.server.routing.*
import kotlinx.coroutines.*
import org.jetbrains.exposed.v1.jdbc.Database

internal fun Application.waitlistController(db: Database, notifications: NotificationService, runTimer: Boolean) {
    val list = Waitlist(db)
    routing {
        authenticate {
            route("/api/events/{eventId}/waitlist") {
                get { call.waitStatus(list, null) }
                post { call.waitStatus(list, call.receive<WaitChange>()) }
            }
        }
    }
    if (runTimer) launch(Dispatchers.IO) {
        while (isActive) {
            try {
                for (event in list.events()) {
                    try {
                        for (push in list.tick(event)) notifications.pushWaitlist(push.user, push.id, push.notice)
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Exception) {
                        log.warn("Waitlist update failed for event {}", event, e)
                    }
                }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                log.warn("Unable to read waitlists", e)
            }
            delay(15000)
        }
    }
}

private suspend fun ApplicationCall.waitStatus(list: Waitlist, change: WaitChange?) {
    val event = parameters["eventId"]?.toIntOrNull() ?: return respond(HttpStatusCode.BadRequest)
    val caller = user.id.value
    response.headers.append(HttpHeaders.CacheControl, "private, no-store")
    val status = try {
        withContext(Dispatchers.IO) { list.status(event, caller, change) }
    } catch (_: WaitDenied) {
        return respond(HttpStatusCode.Forbidden)
    } catch (e: WaitConflict) {
        return respond(HttpStatusCode.Conflict, e.message ?: "Place indisponible.")
    } catch (_: IllegalArgumentException) {
        return respond(HttpStatusCode.BadRequest)
    }
    respond(status)
}
