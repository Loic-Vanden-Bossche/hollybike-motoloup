package hollybike.api.routing.controller

import hollybike.api.isTestEnv
import hollybike.api.plugins.user
import hollybike.api.services.fuel.*
import io.ktor.client.HttpClient
import io.ktor.client.call.body
import io.ktor.client.engine.cio.CIO
import io.ktor.client.plugins.HttpTimeout
import io.ktor.client.plugins.timeout
import io.ktor.client.request.get
import io.ktor.http.HttpStatusCode
import io.ktor.http.isSuccess
import io.ktor.server.application.*
import io.ktor.server.auth.authenticate
import io.ktor.server.request.receive
import io.ktor.server.response.respond
import io.ktor.server.routing.*
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Semaphore
import kotlinx.serialization.Serializable
import org.jetbrains.exposed.v1.jdbc.Database

@Serializable
internal data class FuelArea(val centers: List<List<Double>>)

private const val brandsUrl = "https://www.data.gouv.fr/api/1/datasets/r/0207ded0-2d19-47af-b1a6-62915ec1b721"
private const val refreshInterval = 15 * 60 * 1000L

internal suspend fun downloadStations(client: HttpClient): List<FuelStation> {
    val response = client.get("https://donnees.roulez-eco.fr/opendata/instantane_ruptures") {
        timeout { requestTimeoutMillis = 60000 }
    }
    check(response.status.isSuccess())
    return readStations(response.body<ByteArray>())
}

fun Application.fuelController(db: Database) {
    val store = FuelStore(db)
    val ranges = FuelRangeStore(db)
    val client = HttpClient(CIO) {
        install(HttpTimeout) { requestTimeoutMillis = 6500 }
    }
    monitor.subscribe(ApplicationStopped) { client.close() }
    val routingService = FuelRouting(IgnRoutes(client)::fetch)
    val slots = Semaphore(8)
    val brands = FuelBrands()
    // A slow or unavailable directory must never delay prices or routing.
    if (!isTestEnv) launch(Dispatchers.IO) {
        while (isActive) {
            try {
                val response = client.get(brandsUrl) {
                    timeout { requestTimeoutMillis = 30_000 }
                }
                check(response.status == HttpStatusCode.OK)
                val csv = response.body<ByteArray>().decodeToString(throwOnInvalidSequence = true)
                brands.publish(csv, System.currentTimeMillis())
                delay(24 * 60 * 60 * 1000L)
            } catch (e: Exception) {
                currentCoroutineContext().ensureActive()
                log.warn("Fuel brand directory unavailable ({}), keeping previous names", e.javaClass.simpleName)
                delay(60 * 60 * 1000L)
            }
        }
    }

    if (!isTestEnv) launch(Dispatchers.IO) {
        while (isActive) {
            try {
                val now = System.currentTimeMillis()
                val elapsed = now - store.lastUpdate()
                if (elapsed >= refreshInterval) {
                    val rows = downloadStations(client)
                    store.publish(rows, now)
                    log.info("Updated fuel catalog ({} stations)", rows.size)
                }
                delay(if (elapsed in 0 until refreshInterval) refreshInterval - elapsed else refreshInterval)
            } catch (e: Exception) {
                currentCoroutineContext().ensureActive()
                log.warn("Fuel feed unavailable ({}), keeping last valid catalog", e.javaClass.simpleName)
                delay(60_000)
            }
        }
    }

    if (!isTestEnv) launch(Dispatchers.IO) {
        while (isActive) {
            try {
                ranges.expire()
            } catch (e: Exception) {
                currentCoroutineContext().ensureActive()
                log.warn("Fuel range cleanup unavailable ({})", e.javaClass.simpleName)
            }
            delay(15 * 60 * 1000L)
        }
    }

    routing {
        authenticate {
            route("/api/fuel") {
                post("/range") {
                    val request = call.receive<RangeRequest>()
                    if (!request.valid()) return@post call.respond(HttpStatusCode.BadRequest)
                    val id = call.user.id.value
                    val result = withContext(Dispatchers.IO) { ranges.update(id, request) }
                        ?: return@post call.respond(HttpStatusCode.Forbidden)
                    call.respond(result)
                }
                post("/stations") {
                    val area = call.receive<FuelArea>()
                    if (area.centers.size !in 1..64 || !area.centers.all { it.validPoint() }) {
                        return@post call.respond(HttpStatusCode.BadRequest)
                    }
                    val result = withContext(Dispatchers.IO) { store.search(area.centers) }
                    if (result.fetchedAt == 0L) return@post call.respond(HttpStatusCode.ServiceUnavailable)
                    call.respond(brands.enrich(result))
                }
                post("/route") {
                    val input = call.receive<FuelTrip>()
                    if (!input.valid()) return@post call.respond(HttpStatusCode.BadRequest)
                    if (!slots.tryAcquire()) return@post call.respond(HttpStatusCode.TooManyRequests)
                    try {
                        val station = withContext(Dispatchers.IO) { store.station(input.stationId) }
                            ?: return@post call.respond(HttpStatusCode.NotFound)
                        val result = try {
                            routingService.calculate(input, station)
                        } catch (e: Exception) {
                            currentCoroutineContext().ensureActive()
                            // Provider exceptions can contain locations. Do not log them.
                            return@post call.respond(HttpStatusCode.BadGateway)
                        }
                        if (result == null) return@post call.respond(HttpStatusCode.UnprocessableEntity)
                        call.respond(result)
                    } finally {
                        slots.release()
                    }
                }
            }
        }
    }
}
