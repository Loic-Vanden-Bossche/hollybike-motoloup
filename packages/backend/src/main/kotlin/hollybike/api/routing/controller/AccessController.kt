package hollybike.api.routing.controller

import hollybike.api.exceptions.PasswordInvalid
import hollybike.api.exceptions.UserAlreadyExists
import hollybike.api.json
import hollybike.api.plugins.user
import hollybike.api.services.access.*
import hollybike.api.services.auth.AuthService
import hollybike.api.services.waitlist.WaitConflict
import hollybike.api.services.waitlist.WaitDenied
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
import org.jetbrains.exposed.v1.jdbc.Database

internal fun Application.accessController(db: Database, auth: AuthService) {
    val store = AccessStore(db, auth)
    routing {
        // Tokens travel in the request body so they cannot appear in URL logs.
        post("/api/discovery") {
            call.accessResponse { store.visit(call.accessBody<DiscoveryChange>()) }
        }
        post("/api/discovery/signup") {
            call.accessResponse { store.signup(call.accessBody<PassSignup>()) }
        }
        authenticate {
            post("/api/discovery/link") {
                call.accessResponse {
                    store.link(call.accessBody<PassLink>().pass, call.user.id.value)
                    HttpStatusCode.NoContent
                }
            }
            route("/api/events/{eventId}/access") {
                get { call.accessResponse { store.board(call.accessEvent(), call.user.id.value, null) } }
                post { call.accessResponse { store.board(call.accessEvent(), call.user.id.value, call.accessBody<AccessChange>()) } }
            }
            route("/api/meetings") {
                get { call.accessResponse { store.meetings(call.user.id.value, null) } }
                post { call.accessResponse { store.meetings(call.user.id.value, call.accessBody<AccessChange>()) } }
            }
        }
    }
}

private fun ApplicationCall.accessEvent(): Int = requireNotNull(parameters["eventId"]?.toIntOrNull())

private suspend inline fun <reified T> ApplicationCall.accessBody(): T {
    val bytes = receiveChannel().readBuffer(8193L).readByteArray()
    require(bytes.size <= 8192)
    return json.decodeFromString<T>(bytes.decodeToString())
}

private suspend inline fun <reified T : Any> ApplicationCall.accessResponse(crossinline load: suspend () -> T?) {
    response.headers.append(HttpHeaders.CacheControl, "private, no-store")
    val result = try {
        withContext(Dispatchers.IO) { load() }
    } catch (_: PassGone) {
        return respond(HttpStatusCode.Gone)
    } catch (_: WaitDenied) {
        return respond(HttpStatusCode.Forbidden)
    } catch (e: WaitConflict) {
        return respond(HttpStatusCode.Conflict, e.message ?: "Accès indisponible.")
    } catch (_: UserAlreadyExists) {
        return respond(HttpStatusCode.Conflict, "Connectez-vous au compte existant pour rattacher votre sortie.")
    } catch (e: PasswordInvalid) {
        return respond(HttpStatusCode.BadRequest, e.message ?: "Mot de passe invalide.")
    } catch (_: IllegalArgumentException) {
        return respond(HttpStatusCode.BadRequest)
    }
    if (result == null) respond(HttpStatusCode.NoContent) else respond(result)
}
