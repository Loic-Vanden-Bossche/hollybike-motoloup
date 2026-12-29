package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.*
import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.auth.authenticate
import io.ktor.server.request.receive
import io.ktor.server.response.respond
import io.ktor.server.routing.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.jetbrains.exposed.v1.jdbc.Database

internal fun Application.sectionController(db: Database) {
    routing {
        get("/api/difficulty/{token}") {
            call.sectionResult { db.publicDifficulty(requireNotNull(call.parameters["token"])) }
        }
        authenticate {
            get("/api/sections") {
                call.sectionResult { db.sections(call.user.id.value) }
            }
            patch("/api/sections") {
                val change = call.receive<SectionEdit>()
                call.sectionResult { db.sections(call.user.id.value, change) }
            }
            route("/api/events/{id}/difficulty-link") {
                post {
                    call.sectionResult {
                        requireNotNull(db.difficultyLink(call.user.id.value, requireNotNull(call.parameters["id"]).toInt(), false))
                    }
                }
                delete {
                    call.sectionResult {
                        db.difficultyLink(call.user.id.value, requireNotNull(call.parameters["id"]).toInt(), true)
                        HttpStatusCode.NoContent
                    }
                }
            }
        }
    }
}

private suspend inline fun <reified T : Any> ApplicationCall.sectionResult(crossinline load: () -> T) {
    response.headers.append(HttpHeaders.CacheControl, "no-store")
    try {
        respond(withContext(Dispatchers.IO) { load() })
    } catch (_: SectionDenied) {
        respond(HttpStatusCode.Forbidden)
    } catch (_: SectionConflict) {
        respond(HttpStatusCode.Conflict)
    } catch (_: SectionMissing) {
        respond(HttpStatusCode.NotFound)
    } catch (_: IllegalArgumentException) {
        respond(HttpStatusCode.BadRequest)
    }
}
