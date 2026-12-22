package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.places.*
import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.auth.authenticate
import io.ktor.server.request.receiveChannel
import io.ktor.server.response.*
import io.ktor.server.routing.*
import io.ktor.utils.io.readBuffer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.io.readByteArray
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database

internal fun Application.clubPlaceController(db: Database) {
    val store = ClubPlaces(db)
    routing {
        authenticate {
            route("/api/places") {
                get {
                    call.clubResult { user ->
                        val after = call.request.queryParameters["after"]?.toInt() ?: 0
                        require(after >= 0)
                        store.list(user, after)
                    }
                }
                get("locations") {
                    call.clubResult { store.locations(it) }
                }
                get("{place}") {
                    call.clubResult { store.read(it, call.parameters["place"]!!.toInt()) }
                }
                get("{place}/photos/{post}") {
                    call.clubResult { store.photo(it, call.parameters["place"]!!.toInt(), call.parameters["post"]!!.toInt()) }
                }
                post {
                    val bytes = call.receiveChannel().readBuffer(280001L).readByteArray()
                    if (bytes.size > 280000) return@post call.respond(HttpStatusCode.PayloadTooLarge)
                    call.clubResult { store.write(it, Json.decodeFromString<PlaceChange>(bytes.decodeToString())) }
                }
            }
        }
    }
}

private suspend inline fun <reified T> ApplicationCall.clubResult(crossinline load: (Int) -> T) {
    response.headers.append(HttpHeaders.CacheControl, "private, no-store")
    val caller = user.id.value
    val result = try {
        withContext(Dispatchers.IO) { load(caller) }
    } catch (_: PlaceMissing) {
        return respond(HttpStatusCode.NotFound)
    } catch (_: PlaceForbidden) {
        return respond(HttpStatusCode.Forbidden)
    } catch (_: PlaceConflict) {
        return respond(HttpStatusCode.Conflict)
    } catch (_: IllegalArgumentException) {
        return respond(HttpStatusCode.BadRequest)
    }
    when (result) {
        null -> respond(HttpStatusCode.NoContent)
        is ByteArray -> respondBytes(result, ContentType.Image.JPEG)
        else -> respond(result)
    }
}
