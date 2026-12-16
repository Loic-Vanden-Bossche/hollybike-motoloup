package hollybike.api.routing.controller

import hollybike.api.plugins.user
import hollybike.api.repository.*
import hollybike.api.services.storage.StorageService
import hollybike.api.types.user.EUserScope
import hollybike.api.utils.get
import hollybike.api.utils.delete
import io.ktor.http.HttpStatusCode
import io.ktor.resources.Resource
import io.ktor.server.application.Application
import io.ktor.server.auth.authenticate
import io.ktor.server.request.receive
import io.ktor.server.resources.post
import io.ktor.server.response.respond
import io.ktor.server.routing.routing
import kotlinx.serialization.Serializable
import org.jetbrains.exposed.v1.core.*
import org.jetbrains.exposed.v1.core.dao.id.IntIdTable
import org.jetbrains.exposed.v1.jdbc.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction

@Resource("/api/reports")
class Reports {
    @Resource("{id}")
    class Id(val reports: Reports = Reports(), val id: Int)

    @Resource("{id}/photo")
    class Photo(val reports: Reports = Reports(), val id: Int)
}

@Serializable
data class ReportInput(val kind: String, val target: Int, val reason: String)

@Serializable
data class ReportItem(val id: Int, val kind: String, val target: Int, val reason: String, val preview: String?)

private object Queue : IntIdTable("moderation_reports") {
    val association = reference("association", Associations)
    val reporter = reference("reporter", Users)
    val kind = varchar("kind", 12)
    val target = integer("target")
    val reason = varchar("reason", 48)
}

class ReportController(application: Application, db: Database, storage: StorageService) {
    init {
        application.routing {
            authenticate {
                post<Reports> {
                    val input = call.receive<ReportInput>()
                    if (input.reason !in setOf("harassment", "inappropriate", "privacy", "spam", "other")) {
                        return@post call.respond(HttpStatusCode.BadRequest)
                    }
                    val user = call.user
                    val accepted = transaction(db) {
                        val club = user.association.id
                        val targetClub = when (input.kind) {
                            "user" -> User.findById(input.target)?.association
                            "event" -> Event.findById(input.target)?.association
                            "photo" -> EventImage.findById(input.target)?.event?.association
                            else -> null
                        }
                        if (targetClub?.id != club) return@transaction false
                        Queue.insertIgnore {
                            it[association] = club
                            it[reporter] = user.id
                            it[kind] = input.kind
                            it[target] = input.target
                            it[reason] = input.reason
                        }
                        true
                    }
                    call.respond(if (accepted) HttpStatusCode.Accepted else HttpStatusCode.NotFound)
                }

                get<Reports>(EUserScope.Admin) {
                    val user = call.user
                    val reports = transaction(db) {
                        val club = user.association.id
                        Queue.selectAll().where { Queue.association eq club }
                            .orderBy(Queue.id).limit(100).map {
                                val target = it[Queue.target]
                                val kind = it[Queue.kind]
                                val preview = if (kind == "photo") EventImage.findById(target)
                                    ?.takeIf { photo -> photo.event.association.id == club }?.signedPath else null
                                ReportItem(it[Queue.id].value, kind, target, it[Queue.reason], preview)
                            }
                    }
                    call.respond(reports)
                }

                delete<Reports.Photo>(EUserScope.Admin) { report ->
                    val user = call.user
                    val (photoId, path) = transaction(db) {
                        val club = user.association.id
                        val item = Queue.selectAll().where {
                            (Queue.id eq report.id) and (Queue.association eq club) and (Queue.kind eq "photo")
                        }.singleOrNull() ?: return@transaction null
                        val photo = EventImage.findById(item[Queue.target]) ?: return@transaction null
                        if (photo.event.association.id != club) return@transaction null
                        photo.id.value to photo.path
                    } ?: return@delete call.respond(HttpStatusCode.NotFound)
                    // Keep the report available for retry if object storage is unavailable.
                    storage.delete(path)
                    transaction(db) {
                        val club = user.association.id
                        EventImage.findById(photoId)?.takeIf {
                            it.event.association.id == club && it.path == path
                        }?.delete()

                        Queue.deleteWhere {
                            (Queue.association eq club) and (Queue.kind eq "photo") and (Queue.target eq photoId)
                        }
                    }
                    call.respond(HttpStatusCode.NoContent)
                }

                delete<Reports.Id>(EUserScope.Admin) { report ->
                    val user = call.user
                    val removed = transaction(db) {
                        Queue.deleteWhere { (Queue.id eq report.id) and (Queue.association eq user.association.id) }
                    }
                    call.respond(if (removed == 1) HttpStatusCode.NoContent else HttpStatusCode.NotFound)
                }
            }
        }
    }
}
