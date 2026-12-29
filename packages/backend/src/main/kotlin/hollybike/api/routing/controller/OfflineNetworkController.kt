package hollybike.api.routing.controller

import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.auth.authenticate
import io.ktor.server.request.receiveChannel
import io.ktor.server.response.*
import io.ktor.server.routing.*
import io.ktor.utils.io.readBuffer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.withContext
import kotlinx.io.readByteArray
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import okhttp3.FormBody
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlin.math.abs
import kotlin.math.roundToInt

// Only a grid cell leaves the service. No URL, profile, query text or credentials from the client.
@Serializable
internal data class RescueCell(val south: Double, val west: Double, val north: Double, val east: Double) {
    fun query(): String {
        require(south in -85.0..85.0 && north in -85.0..85.0 && west in -180.0..180.0 && east in -180.0..180.0)
        val grid = listOf(south, west, north, east).map { coordinate ->
            val tick = (coordinate * 20).roundToInt()
            require(abs(coordinate * 20 - tick) < 0.000001)
            tick
        }
        require(grid[2] - grid[0] in 1..2 && grid[3] - grid[1] in 1..2)
        val area = grid.joinToString(",") { (it / 20.0).toString() }
        return """[out:json][timeout:25];(way[highway]($area);rel["type"="restriction"]($area););(._;>;);out body qt;"""
    }
}

internal fun isNetwork(bytes: ByteArray): Boolean = try {
    val result = Json.parseToJsonElement(bytes.decodeToString(throwOnInvalidSequence = true)).jsonObject
    "remark" !in result && result["elements"] is JsonArray && result["osm3s"]?.jsonObject
        ?.get("timestamp_osm_base")?.jsonPrimitive?.contentOrNull?.let { java.time.Instant.parse(it) } != null
} catch (_: IllegalArgumentException) {
    false
} catch (_: java.time.DateTimeException) {
    false
} catch (_: java.nio.charset.CharacterCodingException) {
    false
}

internal fun Application.offlineNetworkController() {
    val endpoint = System.getenv("HOLLYBIKE_OVERPASS_URL")?.trim()?.toHttpUrlOrNull()?.takeIf {
        it.username.isEmpty() && it.password.isEmpty() && it.query == null && it.fragment == null
    }
    val requests = Semaphore(2)
    val client by lazy {
        OkHttpClient.Builder().followRedirects(false).followSslRedirects(false)
            .readTimeout(30, TimeUnit.SECONDS).callTimeout(35, TimeUnit.SECONDS).build()
    }
    routing {
        authenticate {
            post("/api/offline/network") {
                val input = call.receiveChannel().readBuffer(513L).readByteArray()
                if (input.size > 512) return@post call.respond(HttpStatusCode.PayloadTooLarge)
                val query = try {
                    Json.decodeFromString<RescueCell>(input.decodeToString()).query()
                } catch (_: IllegalArgumentException) {
                    return@post call.respond(HttpStatusCode.BadRequest)
                }
                if (endpoint == null) return@post call.respond(HttpStatusCode.ServiceUnavailable)
                if (!requests.tryAcquire()) return@post call.respond(HttpStatusCode.TooManyRequests)
                val bytes = try {
                    withContext(Dispatchers.IO) {
                        val request = Request.Builder().url(endpoint).header("User-Agent", "HollyBike/1.0 (offline corridor)")
                            .post(FormBody.Builder().add("data", query).build()).build()
                        client.newCall(request).execute().use { reply ->
                            if (!reply.isSuccessful) return@use null
                            val body = reply.body.byteStream().readNBytes(8_000_001)
                            body.takeIf { it.size <= 8_000_000 && isNetwork(it) }
                        }
                    }
                } catch (_: IOException) {
                    null
                } finally {
                    requests.release()
                }
                if (bytes == null) return@post call.respond(HttpStatusCode.BadGateway)
                call.response.header(HttpHeaders.CacheControl, "private, no-store")
                call.respondBytes(bytes, ContentType.Application.Json)
            }
        }
    }
}
