package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.*
import hollybike.api.services.storage.StorageService
import hollybike.api.types.association.ClubBrand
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

// Five images of up to 175 KB each, base64-encoded, plus the studio's text fields.
private const val MAX_BRAND_BYTES = 1_200_000

internal fun Application.clubBrandController(db: Database, storage: StorageService) {
    val service = ClubBranding(db, storage)
    routing {
        authenticate {
            route("/api/associations/{club}/branding") {
                get { call.brandResult { caller, id -> service.studio(caller, id) } }
                patch {
                    val bytes = call.receiveChannel().readBuffer(MAX_BRAND_BYTES + 1L).readByteArray()
                    if (bytes.size > MAX_BRAND_BYTES) return@patch call.respond(HttpStatusCode.PayloadTooLarge)
                    call.brandResult { caller, id ->
                        val brand = Json.decodeFromString<ClubBrand>(bytes.decodeToString())
                        mapOf("revision" to service.save(caller, id, brand))
                    }
                }
            }
        }
    }
}

private suspend inline fun <reified T : Any> ApplicationCall.brandResult(crossinline load: suspend (Int, Int?) -> T) {
    response.headers.append(HttpHeaders.CacheControl, "private, no-store")
    val caller = user.id.value
    try {
        val id = parameters["club"]!!.takeUnless { it == "me" }?.toInt()
        respond(withContext(Dispatchers.IO) { load(caller, id) })
    } catch (_: BrandMissing) {
        respond(HttpStatusCode.NotFound)
    } catch (_: BrandForbidden) {
        respond(HttpStatusCode.Forbidden)
    } catch (_: BrandConflict) {
        respond(HttpStatusCode.Conflict)
    } catch (_: IllegalArgumentException) {
        respond(HttpStatusCode.BadRequest)
    }
}
