package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.NotificationService
import hollybike.api.services.notifications.InboxChange
import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.auth.authenticate
import io.ktor.server.request.receive
import io.ktor.server.response.respond
import io.ktor.server.routing.*
import kotlinx.coroutines.*

internal fun Application.inboxController(service: NotificationService, runTimer: Boolean) {
    routing {
        authenticate {
            route("/api/notifications/inbox") {
                get {
                    call.response.headers.append(HttpHeaders.CacheControl, "private, no-store")
                    val member = call.user.id.value
                    val query = call.request.queryParameters
                    val before = query["before"]?.toIntOrNull()
                    if ("before" in query && (before == null || before < 1)) return@get call.respond(HttpStatusCode.BadRequest)
                    call.respond(withContext(Dispatchers.IO) {
                        service.inbox.page(
                            member, before, query["unread"] == "true", query["summary"] == "true",
                            offers = query["offers"] == "true"
                        )
                    })
                }
                post {
                    call.response.headers.append(HttpHeaders.CacheControl, "private, no-store")
                    val member = call.user.id.value
                    val change = call.receive<InboxChange>()
                    val result = try {
                        withContext(Dispatchers.IO) { service.inbox.change(member, change) }
                    } catch (_: IllegalArgumentException) {
                        return@post call.respond(HttpStatusCode.BadRequest)
                    }
                    if (result == null) call.respond(HttpStatusCode.NotFound) else call.respond(result)
                }
            }
        }
    }
    if (!runTimer) return
    launch(Dispatchers.IO) {
        while (isActive) {
            try {
                service.delivery.reminders()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                log.warn("Ride reminder scan failed ({})", e.javaClass.simpleName)
            }
            delay(60_000)
        }
    }
    service.weather?.let { watch ->
        launch(Dispatchers.IO) {
            while (isActive) {
                try {
                    watch.scan()
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    // Neither the forecast URL nor event details belong in logs.
                    log.warn("Ride weather scan failed ({})", e.javaClass.simpleName)
                }
                delay(15 * 60_000L)
            }
        }
    }
    // Bound Firebase concurrency without holding up urgent alerts behind a slow device.
    repeat(3) {
        launch(Dispatchers.IO) {
            while (isActive) {
                try {
                    if (service.deliverNext()) continue
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    log.warn("Notification delivery failed ({})", e.javaClass.simpleName)
                }
                delay(3_000)
            }
        }
    }
}
