package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.ExpenseService
import hollybike.api.services.travel.*
import hollybike.api.services.trip.TripConflict
import hollybike.api.services.trip.TripDenied
import hollybike.api.types.expense.PaymentChange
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

internal fun Application.travelController(db: Database, expenses: ExpenseService) {
    val links = FamilyStore(db)
    val documents = DocumentStore(db)
    routing {
        post("/api/voyage/family") {
            call.travel {
                val arrival = links.publicView(payload<FamilyToken>().token)
                if (arrival == null) respond(HttpStatusCode.NotFound) else respond(arrival)
            }
        }
        authenticate {
            route("/api/events/{eventId}") {
                route("voyage/family") {
                    get { call.travel { respond(links.account(eventNumber(), user.id.value)) } }
                    post { call.travel { respond(links.account(eventNumber(), user.id.value, payload<FamilyChange>())) } }
                }
                route("voyage/documents") {
                    get { call.travel { respond(documents.folder(eventNumber(), user.id.value)) } }
                    post {
                        call.travel {
                            respond(documents.folder(eventNumber(), user.id.value, payload<DocumentChange>(4200000)))
                        }
                    }
                }
                post("expenses/payments") {
                    call.travel {
                        val result = expenses.statement(user, eventNumber(), payload<PaymentChange>())
                        if (result == null) respond(HttpStatusCode.Forbidden) else respond(result)
                    }
                }
            }
        }
    }
}

private fun ApplicationCall.eventNumber() = requireNotNull(parameters["eventId"]?.toIntOrNull())
private class TravelSizeExceeded : Exception()

private suspend inline fun <reified T> ApplicationCall.payload(limit: Int = 4096): T {
    val bytes = receiveChannel().readBuffer(limit + 1L).readByteArray()
    if (bytes.size > limit) throw TravelSizeExceeded()
    return Json.decodeFromString<T>(bytes.decodeToString())
}

private suspend fun ApplicationCall.travel(body: suspend ApplicationCall.() -> Unit) {
    response.header(HttpHeaders.CacheControl, "private, no-store")
    try {
        withContext(Dispatchers.IO) { body() }
    } catch (_: TripDenied) {
        respond(HttpStatusCode.Forbidden)
    } catch (_: TripConflict) {
        respond(HttpStatusCode.Conflict)
    } catch (_: TravelSizeExceeded) {
        respond(HttpStatusCode.PayloadTooLarge)
    } catch (_: IllegalArgumentException) {
        respond(HttpStatusCode.BadRequest)
    }
}
