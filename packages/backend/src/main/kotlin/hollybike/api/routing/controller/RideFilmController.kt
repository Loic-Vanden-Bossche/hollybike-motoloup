package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.film.*
import hollybike.api.signatureService
import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.auth.authenticate
import io.ktor.server.request.receive
import io.ktor.server.response.respond
import io.ktor.server.routing.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.jetbrains.exposed.v1.jdbc.Database

internal fun Application.rideFilmController(db: Database, sign: (String) -> String = { signatureService.sign(it) }) {
    val store = FilmStore(db)
    routing {
        authenticate {
            route("/api/events/{eventId}/film") {
                get { call.reel(store, sign, null) }
                put { call.reel(store, sign, call.receive<FilmConsent>()) }
            }
        }
    }
}

private suspend fun ApplicationCall.reel(store: FilmStore, sign: (String) -> String, edit: FilmConsent?) {
    val event = parameters["eventId"]?.toIntOrNull() ?: return respond(HttpStatusCode.BadRequest)
    response.headers.append(HttpHeaders.CacheControl, "no-store")
    val caller = user.id.value
    val result = try {
        withContext(Dispatchers.IO) { store.reel(event, caller, edit).signed(sign) }
    } catch (_: FilmDenied) {
        return respond(HttpStatusCode.Forbidden)
    }
    respond(result)
}
