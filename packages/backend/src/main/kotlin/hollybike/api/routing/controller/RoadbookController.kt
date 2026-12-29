package hollybike.api.routing.controller

import hollybike.api.services.roadbook.*
import io.ktor.client.HttpClient
import io.ktor.client.engine.cio.CIO
import io.ktor.client.plugins.HttpTimeout
import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.auth.authenticate
import io.ktor.server.request.receiveChannel
import io.ktor.server.request.receive
import io.ktor.http.content.TextContent
import io.ktor.utils.io.readBuffer
import kotlinx.io.readByteArray
import kotlinx.serialization.json.Json
import kotlinx.coroutines.withTimeoutOrNull
import io.ktor.server.response.respond
import io.ktor.server.routing.*
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.sync.Semaphore

fun Application.roadbookController() {
    val client = HttpClient(CIO) {
        followRedirects = false
        install(HttpTimeout) { requestTimeoutMillis = 14000 }
    }
    monitor.subscribe(ApplicationStopped) { client.close() }
    val service = IgnRoadbook(client)
    val planner = RoadbookPlanner(service::route, service::elevations, CycleRouting(client)::route)
    val conditions = RoadConditions(client)
    routing {
        authenticate {
            roadbookRoutes(planner)
            loopRoutes(planner)
            get("/api/roadbooks/conditions") {
                call.response.headers.append(HttpHeaders.CacheControl, "no-store")
                val bulletin = conditions.current() ?: return@get call.respond(HttpStatusCode.ServiceUnavailable)
                call.respond(bulletin)
            }
        }
    }
}

internal fun Route.roadbookRoutes(planner: RoadbookPlanner) {
    val slots = Semaphore(5)
    post("/api/roadbooks/leg") {
        call.response.headers.append(HttpHeaders.CacheControl, "no-store")
        val request = call.receive<LegRequest>()
        if (!request.valid()) return@post call.respond(HttpStatusCode.BadRequest)
        if (!slots.tryAcquire()) return@post call.respond(HttpStatusCode.TooManyRequests)
        val route = try {
            planner.plan(request)
        } catch (_: CycleUnavailable) {
            return@post call.respond(HttpStatusCode.ServiceUnavailable)
        } catch (_: Exception) {
            currentCoroutineContext().ensureActive()
            return@post call.respond(HttpStatusCode.BadGateway)
        } finally {
            slots.release()
        }
        if (route == null) return@post call.respond(HttpStatusCode.UnprocessableEntity)
        call.respond(route)
    }
}

internal fun Route.loopRoutes(planner: RoadbookPlanner) {
    val loops = Semaphore(2)
    val weather = Semaphore(3)
    post("/api/roadbooks/loops") {
        call.boundedRoute<LoopRequest, LoopResults>(loops, 16384) { request ->
            findLoops(request, planner::plan)
        }
    }
    post("/api/roadbooks/slots") {
        call.boundedRoute<SlotRequest, SlotResults>(weather, 4000000) { compareSlots(it) }
    }
}

private suspend inline fun <reified T, reified R> ApplicationCall.boundedRoute(
    slots: Semaphore, maxBytes: Int, crossinline process: suspend (T) -> R,
) {
    response.headers.append(HttpHeaders.CacheControl, "no-store")
    if (!slots.tryAcquire()) return respond(HttpStatusCode.TooManyRequests)
    val body = try {
        val bytes = receiveChannel().readBuffer(maxBytes + 1L).readByteArray()
        if (bytes.size > maxBytes) return respond(HttpStatusCode.PayloadTooLarge)
        val data = Json.decodeFromString<T>(bytes.decodeToString())
        withTimeoutOrNull(28000) { Json.encodeToString(process(data)) }
            ?: return respond(HttpStatusCode.GatewayTimeout)
    } catch (_: IllegalArgumentException) {
        return respond(HttpStatusCode.BadRequest)
    } catch (_: CycleUnavailable) {
        return respond(HttpStatusCode.ServiceUnavailable)
    } finally {
        slots.release()
    }
    respond(TextContent(body, ContentType.Application.Json))
}
