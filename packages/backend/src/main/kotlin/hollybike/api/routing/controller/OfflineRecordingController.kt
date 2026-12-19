package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.*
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
