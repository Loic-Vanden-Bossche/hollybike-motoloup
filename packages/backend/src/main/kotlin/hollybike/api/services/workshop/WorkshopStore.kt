package hollybike.api.services.workshop

import hollybike.api.services.group.*
import hollybike.api.services.storage.StorageService
import hollybike.api.types.event.EEventStatus
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.security.MessageDigest
import java.sql.Connection
import java.util.HexFormat

internal data class LibraryRef(val id: Int, val name: String, val path: String?, val meters: Int?, val stamp: String)
internal data class StepRef(
    val step: Int, val name: String, val activity: String, val version: Int, val reviewer: Int?,
    val route: LibraryRef, val pauses: List<Int>?, val base: String,
)

internal class WorkshopRoom(val sql: Connection, val ride: RideSession, private val edit: Boolean) {
    val event = ride.event
    val self = ride.caller.id
    val manager = ride.caller.organizer
    val now = ride.group.now
    val phase = ride.group.phase
    val steps by lazy { readSteps() }
    val meta by lazy {
        sql.prepareStatement("SELECT name,association,activity FROM events WHERE id_event=?").use {
            it.setInt(1, event)
            it.executeQuery().use { r ->
                if (!r.next()) throw GroupDenied()
                Triple(r.getString(1), r.getInt(2), r.getString(3))
            }
        }
    }

    fun organizer() {
        if (!manager) throw GroupDenied()
    }

    fun beforeDeparture() {
        if (phase !in setOf(EEventStatus.Pending, EEventStatus.Scheduled) || ride.group.start <= now) throw GroupConflict()
    }

    fun step(id: Int?): StepRef = steps.find { it.step == id } ?: throw GroupDenied()

    fun current(change: WorkshopChange): StepRef {
        val step = step(change.step)
        if (change.base != step.base) throw GroupConflict()
        return step
    }

    fun affected(ref: StepRef) = ride.group.members.filter {
        ride.allowedStep(it, ref.step, ref.activity, manage = false)
    }

    fun library(id: Int): LibraryRef = sql.prepareStatement("""
        SELECT name,file,total_distance,xmin::text FROM journeys WHERE id_journey=? AND association=?
    """ + if (edit) " FOR SHARE" else "").use {
        it.setInt(1, id)
        it.setInt(2, meta.second)
        it.executeQuery().use { r ->
            if (!r.next()) throw GroupDenied()
            LibraryRef(id, r.getString(1), r.getString(2), r.getObject(3) as Int?, r.getString(4))
        }
    }

    private fun readSteps(): List<StepRef> = sql.prepareStatement("""
        SELECT s.id_event_journey_step,coalesce(s.name,j.name),s.activity,s.workshop_version,s.reviewer,
               s.journey,j.name,j.file,j.total_distance,j.xmin::text,s.pause_minutes
        FROM event_journey_steps s JOIN events e ON e.id_event=s.event
        JOIN journeys j ON j.id_journey=s.journey AND j.association=e.association
        WHERE s.event=? ORDER BY s.position
    """ + if (edit) " FOR UPDATE OF s FOR SHARE OF j" else "").use {
        it.setInt(1, event)
        it.executeQuery().use { r -> buildList {
            while (r.next()) {
                val id = r.getInt(1)
                val activity = r.getString(3)
                if (!ride.allowedStep(ride.caller, id, activity)) continue
                val route = LibraryRef(r.getInt(6), r.getString(7), r.getString(8), r.getObject(9) as Int?, r.getString(10))
                val version = r.getInt(4)
                val pauses = r.getString(11)?.split(',')?.mapNotNull { it.toIntOrNull() }
                // A re-upload may reuse its storage key. Include the library row's revision,
                // but never other steps' timestamps, assignments or comments.
                val stamp = "$event/$id/$version/${route.id}/${route.stamp}/$activity/$pauses"
                val base = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(stamp.encodeToByteArray()))
                add(StepRef(id, r.getString(2), activity, version, r.getObject(5) as Int?, route, pauses, base))
            }
        } }
    }

    fun portion(ref: StepRef): Portion {
        val proposals = mutableListOf<Proposal>()
        val editions = mutableListOf<Edition>()
        sql.prepareStatement("""
            SELECT a.id,u.username,a.posted,a.body,a.base,a.state,a.summary,a.version
            FROM workshop_routes a LEFT JOIN users u ON a.author=u.id_user AND u.association=?
            WHERE a.step=? ORDER BY a.id DESC
        """).use {
            it.setInt(1, meta.second)
            it.setInt(2, ref.step)
            it.executeQuery().use { r ->
                while (r.next()) {
                    val variant = Json.decodeFromString<Variant>(r.getString(7))
                    if (r.getString(6) == "history") editions.add(Edition(r.getInt(8), r.getLong(3), variant))
                    else proposals.add(Proposal(r.getInt(1), r.getString(2) ?: "Ancien membre", r.getLong(3),
                        r.getString(4), r.getString(5), r.getString(6), variant))
                }
            }
        }
        val comments = sql.prepareStatement("""
            SELECT u.username,c.posted,c.body,c.km FROM workshop_comments c
            LEFT JOIN users u ON c.author=u.id_user AND u.association=?
            WHERE c.step=? ORDER BY c.id
        """).use {
            it.setInt(1, meta.second)
            it.setInt(2, ref.step)
            it.executeQuery().use { r -> buildList {
                while (r.next()) add(WorkshopComment(r.getString(1) ?: "Ancien membre", r.getLong(2),
                    r.getString(3), r.getObject(4) as Double?))
            } }
        }
        val members = affected(ref)
        val groups = members.mapNotNull { member ->
            ride.branch(member.id)?.takeIf { manager || self in it.members }?.name ?: paceLabel(member.pace)
        }.distinct()
        val current = Variant(ref.route.id, ref.route.name, ref.route.meters,
            ref.route.meters?.let { travelMinutes(it, speedFor(ref.activity)) }, ref.pauses.orEmpty(), emptyList())
        val reviewer = members.firstOrNull { it.id == ref.reviewer }
        return Portion(ref.step, ref.name, ref.activity, ref.base, ref.version,
            reviewer?.id, if (manager) members.map { it.id } else emptyList(), reviewer?.name,
            members.size, groups, current, proposals, editions, comments)
    }
}

internal class WorkshopStore(private val db: Database, private val storage: StorageService) {
    private fun <T> enter(event: Int, user: Int, edit: Boolean, block: WorkshopRoom.() -> T): T = transaction(db) {
        val sql = connection.connection as Connection
        if (!edit) sql.createStatement().use { it.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY") }
        val ride = sql.rideSession(event, user, edit, includeClosed = true)
        if (ride.mealOnly) throw GroupDenied()
        WorkshopRoom(sql, ride, edit).block()
    }

    // Read files outside SQL transactions. A missing map never suppresses a field note.
    private suspend fun bytes(path: String?): ByteArray? = try {
        path?.let { storage.retrieve(it) }
    } catch (e: CancellationException) {
        throw e
    } catch (_: Exception) {
        null
    }

    private suspend fun track(path: String?) = bytes(path)?.let {
        try {
            WorkshopTrack.read(it)
        } catch (_: IllegalArgumentException) {
            null
        } catch (_: GroupConflict) {
            null
        }
    }

    suspend fun view(event: Int, user: Int, draft: Int? = null): Workshop {
        val (page, refs, measured) = enter(event, user, false) {
            val report = if (manager && phase == EEventStatus.Finished) report() else null
            val members = if (manager) ride.group.members.map { Volunteer(it.id, it.name) } else emptyList()
            Triple(Workshop(event, meta.first, self, manager, phase, ride.group.start, ride.group.finish,
                members, steps.map(::portion), notes(), report?.first, draft), steps, report?.second)
        }
        val routes = page.steps.zip(refs).map { (step, ref) ->
            val route = track(ref.route.path)
            if (route == null) step else step.copy(current = route.summary(ref.route.id, ref.route.name, ref.activity, ref.pauses))
        }
        val report = page.report?.let { original ->
            original.copy(steps = original.steps.map { result ->
                val path = measured?.get(result.step)
                if (path == null) result else result.personal(track(path))
            })
        }
        return page.copy(steps = routes, report = report)
    }

    fun media(event: Int, user: Int, id: Int) = enter(event, user, false) { media(id) }

    suspend fun simulate(event: Int, user: Int, change: WorkshopChange): Simulation {
        val (ride, refs) = enter(event, user, false) {
            organizer()
            ride to steps
        }
        return simulateDay(ride, refs.map { it to track(it.route.path) }, change.groups)
    }

    suspend fun gpx(event: Int, user: Int, step: Int, version: Int): ByteArray {
        val (ref, stored) = enter(event, user, false) {
            val ref = this.step(step)
            ref to if (version == ref.version) null else previous(ref, version).second
        }
        val data = stored ?: bytes(ref.route.path) ?: throw GroupConflict()
        return WorkshopTrack.read(data).gpx(ref.name, ref.activity, version)
    }

    suspend fun change(event: Int, user: Int, c: WorkshopChange): Workshop {
        val draft = when (c.action) {
            "next" -> {
                val refs = enter(event, user, false) {
                    organizer()
                    if (phase != EEventStatus.Finished) throw GroupDenied()
                    steps
                }
                val templates = refs.associate { ref ->
                    ref.base to (ref.pauses ?: track(ref.route.path)?.summary(ref.route.id, ref.name, ref.activity, null)?.pauses)
                }
                enter(event, user, true) { nextEdition(c, templates) }
            }
            "propose" -> {
                val library = enter(event, user, false) {
                    beforeDeparture()
                    current(c)
                    library(requireNotNull(c.journey))
                }
                val data = bytes(library.path) ?: throw GroupConflict()
                val track = WorkshopTrack.read(data)
                enter(event, user, true) {
                    beforeDeparture()
                    val step = current(c)
                    if (library(library.id) != library) throw GroupConflict()
                    track.validate(step.activity, c.pauses)
                    val summary = track.summary(library.id, library.name, step.activity, c.pauses?.ifEmpty { null })
                    propose(step, c.body(), summary, data)
                }
                null
            }
            "publish" -> {
                val publication = enter(event, user, true) { preparePublication(c) }
                val original = bytes(publication.step.route.path) ?: throw GroupConflict()
                val previous = WorkshopTrack.read(original)
                val track = WorkshopTrack.read(publication.data)
                // Create the new object with a fresh key. Never replace the shared library file.
                storage.store(publication.data, publication.path, "application/geo+json")
                try {
                    enter(event, user, true) { publish(c, publication, previous, original, track) }
                } catch (e: GroupConflict) {
                    storage.delete(publication.path)
                    throw e
                } catch (e: GroupDenied) {
                    storage.delete(publication.path)
                    throw e
                }
                null
            }
            else -> {
                enter(event, user, true) {
                    when (c.action) {
                        "observe", "update" -> note(c)
                        "assign", "comment", "restore", "approve", "decline" -> review(c)
                        else -> throw IllegalArgumentException()
                    }
                }
                null
            }
        }
        return view(event, user, draft)
    }
}
