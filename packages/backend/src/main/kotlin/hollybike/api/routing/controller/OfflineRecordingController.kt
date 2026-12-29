package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.*
import hollybike.api.services.rider.PersonalRideConflict
import hollybike.api.services.rider.RiderDenied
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
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.security.MessageDigest
import java.util.HexFormat

@Serializable
internal data class RecordingReceipt(val digest: String, val journey: Int)

internal fun Application.offlineRecordingController(service: UserEventPositionService) {
    routing {
        authenticate {
            post("/api/rider/recordings/parts") {
                call.response.headers.append(HttpHeaders.CacheControl, "private, no-store")
                val bytes = call.receiveChannel().readBuffer(530001L).readByteArray()
                if (bytes.size > 530000) return@post call.respond(HttpStatusCode.PayloadTooLarge)
                val actor = call.user
                val result = try {
                    withContext(Dispatchers.IO) {
                        service.recordingParts.process(actor, Json.decodeFromString<RecordingPart>(bytes.decodeToString()))
                    }
                } catch (_: RiderDenied) {
                    return@post call.respond(HttpStatusCode.Forbidden)
                } catch (_: RecordingDenied) {
                    return@post call.respond(HttpStatusCode.Forbidden)
                } catch (_: RecordingConflict) {
                    return@post call.respond(HttpStatusCode.Conflict)
                } catch (_: PersonalRideConflict) {
                    return@post call.respond(HttpStatusCode.Conflict)
                } catch (_: IllegalArgumentException) {
                    return@post call.respond(HttpStatusCode.BadRequest)
                } catch (_: java.nio.charset.CharacterCodingException) {
                    return@post call.respond(HttpStatusCode.BadRequest)
                }
                call.respond(result)
            }
            post("/api/rider/recordings") {
                val bytes = call.receiveChannel().readBuffer(950001L).readByteArray()
                if (bytes.size > 950000) return@post call.respond(HttpStatusCode.PayloadTooLarge)
                val digest = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(bytes))
                val actor = call.user
                val id = try {
                    withContext(Dispatchers.IO) {
                        val recording = Json.decodeFromString<OfflineRecording>(bytes.decodeToString())
                        service.importRecording(actor, recording, digest)
                    }
                } catch (e: AlreadyImported) {
                    e.journey
                } catch (_: RecordingDenied) {
                    return@post call.respond(HttpStatusCode.Forbidden)
                } catch (_: RecordingConflict) {
                    return@post call.respond(HttpStatusCode.Conflict)
                } catch (_: IllegalArgumentException) {
                    return@post call.respond(HttpStatusCode.BadRequest)
                }
                call.respond(RecordingReceipt(digest, id))
            }
        }
    }
}
