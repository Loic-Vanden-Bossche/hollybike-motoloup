package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.group.GroupConflict
import hollybike.api.services.group.GroupDenied
import hollybike.api.services.seasonclub.*
import hollybike.api.services.storage.StorageService
import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.auth.authenticate
import io.ktor.server.request.receiveChannel
import io.ktor.server.response.header
import io.ktor.server.response.respond
import io.ktor.server.routing.*
import io.ktor.utils.io.readBuffer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.io.readByteArray
import kotlinx.serialization.json.*
import org.jetbrains.exposed.v1.jdbc.Database

internal fun Application.seasonClubController(db: Database, storage: StorageService) {
    val store = SeasonClubStore(db, storage.signer.sign)
    routing {
        authenticate {
            route("/api/season/club") {
                get { call.sports { user -> respond(store.view(user)) } }
                post {
                    val bytes = call.receiveChannel().readBuffer(32769L).readByteArray()
                    if (bytes.size > 32768) return@post call.respond(HttpStatusCode.PayloadTooLarge)
                    call.sports { user ->
                        val obj = Json.parseToJsonElement(bytes.decodeToString()).jsonObject
                        when (obj["action"]?.jsonPrimitive?.content) {
                            "preview", "export" -> {
                                val (preview, out) = store.book(user, Json.decodeFromJsonElement<Edition>(obj), storage::retrieve)
                                if (out != null) respond(out) else respond(preview)
                            }
                            else -> respond(store.view(user, Json.decodeFromJsonElement<ClubChange>(obj)))
                        }
                    }
                }
            }
        }
    }
}

private suspend fun ApplicationCall.sports(body: suspend ApplicationCall.(Int) -> Unit) {
    response.header(HttpHeaders.CacheControl, "private, no-store")
    val member = user.id.value
    try {
        withContext(Dispatchers.IO) { body(member) }
    } catch (_: IllegalArgumentException) {
        respond(HttpStatusCode.BadRequest)
    } catch (_: GroupDenied) {
        respond(HttpStatusCode.Forbidden)
    } catch (_: GroupConflict) {
        respond(HttpStatusCode.Conflict)
    }
}
