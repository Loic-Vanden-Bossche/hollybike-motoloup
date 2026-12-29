package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.rider.*
import io.ktor.http.*
import io.ktor.http.content.TextContent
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
        post("/api/collections/shared") {
            call.response.headers.append(HttpHeaders.CacheControl, "no-store")
            val bytes = call.receiveChannel().readBuffer(257L).readByteArray()
            if (bytes.size > 256) return@post call.respond(HttpStatusCode.PayloadTooLarge)
            val key = try {
                Json.decodeFromString<SharedKey>(bytes.decodeToString()).token
            } catch (_: IllegalArgumentException) {
                return@post call.respond(HttpStatusCode.BadRequest)
            }
            val snapshot = withContext(Dispatchers.IO) { db.sharedWishes(key) }
                ?: return@post call.respond(HttpStatusCode.Gone)
            call.respond(snapshot)
        }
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
                get("collections") { call.privateBook { store.collections(it) } }
                post("collections") {
                    val bytes = call.receiveChannel().readBuffer(65537L).readByteArray()
                    if (bytes.size > 65536) return@post call.respond(HttpStatusCode.PayloadTooLarge)
                    call.privateBook {
                        store.collections(it, Json.decodeFromString<CollectionChange>(bytes.decodeToString()))
                    }
                }
                route("personal") {
                    get {
                        val after = call.request.queryParameters["after"]
                        if (call.request.queryParameters["summary"] == "1") {
                            call.privateBook { store.personalCards(it, after?.toLong() ?: 0L) }
                        } else call.privateBook { store.personalIndex(it, after?.toLong() ?: 0L) }
                    }
                    post("{id}/correct") {
                        val bytes = call.receiveChannel().readBuffer(17001L).readByteArray()
                        if (bytes.size > 17000) return@post call.respond(HttpStatusCode.PayloadTooLarge)
                        call.privateBook {
                            store.correctPersonal(it, requireNotNull(call.parameters["id"]).toLong(),
                                Json.decodeFromString<PersonalCorrection>(bytes.decodeToString()))
                        }
                    }
                    get("{id}") {
                        call.privateBook {
                            // Keep long GPS journals compact even with the API's pretty printer enabled.
                            val detail = store.personal(it, requireNotNull(call.parameters["id"]).toLong())
                            TextContent(Json.encodeToString(detail), ContentType.Application.Json)
                        }
                    }
                    post("{id}") {
                        val bytes = call.receiveChannel().readBuffer(PERSONAL_RIDE_BYTES + 1L).readByteArray()
                        if (bytes.size > PERSONAL_RIDE_BYTES) return@post call.respond(HttpStatusCode.PayloadTooLarge)
                        call.privateBook {
                            store.savePersonal(it, requireNotNull(call.parameters["id"]).toLong(),
                                Json.decodeFromString<PersonalWrite>(bytes.decodeToString()))
                        }
                    }
                    post("{id}/delete") {
                        val bytes = call.receiveChannel().readBuffer(257L).readByteArray()
                        if (bytes.size > 256) return@post call.respond(HttpStatusCode.PayloadTooLarge)
                        call.privateBook {
                            store.deletePersonal(it, requireNotNull(call.parameters["id"]).toLong(),
                                Json.decodeFromString<PersonalDelete>(bytes.decodeToString()))
                        }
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
    } catch (_: PersonalRideMissing) {
        return respond(HttpStatusCode.NotFound)
    } catch (_: PersonalRideConflict) {
        return respond(HttpStatusCode.Conflict)
    } catch (_: StaleMaintenance) {
        return respond(HttpStatusCode.Conflict)
    } catch (_: RiderDenied) {
        return respond(HttpStatusCode.Forbidden)
    } catch (_: IllegalArgumentException) {
        return respond(HttpStatusCode.BadRequest)
    }
    respond(result)
}
