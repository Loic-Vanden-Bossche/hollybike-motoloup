package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.services.club.*
import hollybike.api.services.waitlist.WaitConflict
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
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection

internal fun Application.clubLifeController(db: Database) {
    routing {
        get("/api/calendars/{key}") {
            call.response.header(HttpHeaders.CacheControl, "private, no-store")
            val key = call.parameters["key"].orEmpty().removeSuffix(".ics")
            val body = withContext(Dispatchers.IO) {
                transaction(db) { (connection.connection as Connection).calendarFeed(key) }
            }
            if (body == null) call.respond(HttpStatusCode.NotFound)
            else call.respondText(body, ContentType.parse("text/calendar; charset=utf-8"))
        }
        authenticate {
            clubRoute(db, "/api/club/selection", "unused") { _, c: SelectChange? -> selection(c) }
            clubRoute(db, "/api/club/calendar", "unused") { _, c: CalendarChange? -> calendar(c) }
            clubRoute(db, "/api/club/season", "year") { year, c: SeasonChange? -> season(year, c) }
            clubRoute(db, "/api/events/{id}/saddles") { event, c: MatchChange? -> saddles(event, c) }
            clubRoute(db, "/api/events/{id}/welcome") { event, c: MatchChange? -> welcome(event, c) }
            clubRoute(db, "/api/events/{id}/rally") { event, c: RallyChange? -> rally(event, c) }
        }
    }
}

private inline fun <reified C : Any, reified T : Any> Route.clubRoute(
    db: Database, path: String, parameter: String = "id", crossinline action: ClubLife.(Int, C?) -> T,
) {
    val handler: suspend (ApplicationCall, Boolean) -> Unit = handle@{ call, write ->
        call.response.header(HttpHeaders.CacheControl, "private, no-store")
        val member = call.user.id.value
        val id = if (parameter == "unused") 0 else call.parameters[parameter]?.toIntOrNull()
            ?: return@handle call.respond(HttpStatusCode.BadRequest)
        val result = try {
            val bytes = if (write) call.receiveChannel().readBuffer(32769L).readByteArray() else byteArrayOf()
            if (bytes.size > 32768) return@handle call.respond(HttpStatusCode.PayloadTooLarge)
            val change = if (write) Json.decodeFromString<C>(bytes.decodeToString()) else null
            withContext(Dispatchers.IO) {
                transaction(db) { ClubLife.open(connection.connection as Connection, member).action(id, change) }
            }
        } catch (_: Denied) {
            return@handle call.respond(HttpStatusCode.Forbidden)
        } catch (e: Conflict) {
            return@handle call.respondText(e.message.orEmpty(), status = HttpStatusCode.Conflict)
        } catch (e: WaitConflict) {
            return@handle call.respondText(e.message.orEmpty(), status = HttpStatusCode.Conflict)
        } catch (_: IllegalArgumentException) {
            return@handle call.respond(HttpStatusCode.BadRequest)
        }
        call.respond(result)
    }
    get(path) { handler(call, false) }
    post(path) { handler(call, true) }
}
