package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.rider.*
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
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database

internal fun Application.riderController(db: Database, fetch: suspend (String) -> ByteArray?) {
    val store = RiderStore(db)
    routing {
        authenticate {
            route("/api/rider") {
                get { call.privateBook { store.read(it, legacy = call.request.queryParameters["garage"] != "2") } }
                post {
                    val bytes = call.receiveChannel().readBuffer(280001L).readByteArray()
                    if (bytes.size > 280000) return@post call.respond(HttpStatusCode.PayloadTooLarge)
                    call.privateBook {
                        store.read(it, Json.decodeFromString<GarageEdit>(bytes.decodeToString()),
                            legacy = call.request.queryParameters["garage"] != "2")
                    }
                }
                route("maintenance") {
                    get { call.privateBook { store.maintenance(it, null) } }
                    get("{bike}") {
                        call.privateBook { store.maintenance(it, requireNotNull(call.parameters["bike"]).toInt()) }
                    }
                    post("{bike}") {
                        val bytes = call.receiveChannel().readBuffer(5600001L).readByteArray()
                        if (bytes.size > 5600000) return@post call.respond(HttpStatusCode.PayloadTooLarge)
                        call.privateBook {
                            store.maintenance(it, requireNotNull(call.parameters["bike"]).toInt(),
                                Json.decodeFromString<MaintenanceChange>(bytes.decodeToString()))
                        }
                    }
                    get("{bike}/invoice/{id}") {
                        call.privateBook {
                            store.invoice(it, requireNotNull(call.parameters["bike"]).toInt(), requireNotNull(call.parameters["id"]).toInt())
                        }
                    }
                }
                get("outlines") {
                    val query = call.request.queryParameters["ids"]
                    call.privateBook {
                        require(query != null && query.length <= 180)
                        store.outlines(it, query.split(',').map(String::toInt).toSet(), fetch)
                    }
                }
            }
        }
    }
}

private suspend inline fun <reified T : Any> ApplicationCall.privateBook(crossinline load: suspend (Int) -> T) {
    response.headers.append(HttpHeaders.CacheControl, "no-store")
    val owner = user.id.value
    val result = try {
        withContext(Dispatchers.IO) { load(owner) }
    } catch (_: StaleMaintenance) {
        return respond(HttpStatusCode.Conflict)
    } catch (_: RiderDenied) {
        return respond(HttpStatusCode.Forbidden)
    } catch (_: IllegalArgumentException) {
        return respond(HttpStatusCode.BadRequest)
    }
    respond(result)
}
