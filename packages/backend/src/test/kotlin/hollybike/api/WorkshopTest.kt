package hollybike.api

import hollybike.api.base.IntegrationSpec
import hollybike.api.base.auth
import hollybike.api.services.group.CoordinationChange
import hollybike.api.services.group.GroupConflict
import hollybike.api.services.group.GroupDenied
import hollybike.api.services.storage.LocalStorageService
import hollybike.api.services.workshop.*
import hollybike.api.stores.UserStore
import hollybike.api.types.event.EEventStatus
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.client.statement.*
import io.ktor.http.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.awt.image.BufferedImage
import java.io.ByteArrayOutputStream
import java.sql.Connection
import java.util.Base64
import javax.imageio.ImageIO
import kotlin.io.path.createTempDirectory

private data class WorkshopFixture(val event: Int, val first: Int, val second: Int, val alternative: Int)

private suspend fun HttpResponse.workshop(): Workshop {
    status shouldBe HttpStatusCode.OK
    return body()
}

private fun fixture() = transaction {
    fun id(sql: String) = (connection.connection as Connection).createStatement().use { s ->
        s.executeQuery(sql).use { r -> r.next(); r.getInt(1) }
    }
    val event = id("""INSERT INTO events(name,association,status,owner,start_date_time,end_date_time,budget)
        VALUES ('Vercors',2,2,2,NOW()+INTERVAL '1 day',NOW()+INTERVAL '2 days',12000) RETURNING id_event""")
    exec("""INSERT INTO event_participations("user",event,role) VALUES (2,$event,2),(3,$event,1)""")
    fun journey(n: Int) = id("""INSERT INTO journeys(name,creator,association,total_distance,file)
        VALUES('Étape $n',2,2,33000,'original-$n') RETURNING id_journey""")
    fun step(n: Int) = id("""INSERT INTO event_journey_steps(event,journey,position,activity)
        VALUES ($event,${journey(n)},$n,'gravel') RETURNING id_event_journey_step""")
    WorkshopFixture(event, step(1), step(2), journey(3))
}

class WorkshopTest : IntegrationSpec({
    test("isolated reviews, conflicting proposals, versioned publication and GPX") {
        onPremiseTestApp {
            startApplication()
            val f = fixture()
            val root = createTempDirectory("workshop-").toFile()
            try {
                val files = LocalStorageService(root.path, signatureService)
                val store = WorkshopStore(transaction { db }, files)
                for (n in 1..3) {
                    val raw = """{"type":"Feature","properties":{"activity":"gravel","roadbook":{"doc":{"stops":[{"pause":0},{"pause":5},{"pause":0}]}}},"geometry":{"type":"LineString","coordinates":[[5,45],[5.$n,45.1],[5,45.3]]}}"""
                    files.store(raw.encodeToByteArray(), "original-$n", "application/geo+json")
                }
                suspend fun change(c: WorkshopChange, user: Int = 2) = store.change(f.event, user, c)
                val page = store.view(f.event, 2)
                val base = page.steps.first().base
                val proposal = WorkshopChange("propose", f.first, base = base, journey = f.alternative,
                    text = "Éviter la boue", pauses = listOf(0, 20, 0))
                page.steps.first().reviewers.sorted() shouldBe listOf(2, 3)
                change(WorkshopChange("assign", f.first, member = 3))
                val assigned = store.view(f.event, 3).steps.first()
                assigned.assignee shouldBe 3
                assigned.reviewerName shouldBe page.members.single { it.id == 3 }.name
                assigned.reviewers.size shouldBe 0
                shouldThrow<GroupDenied> { change(WorkshopChange("assign", f.first, member = 4)) }
                change(WorkshopChange("comment", f.first, km = 1.2, text = "Virage"), 3)
                change(proposal, 3)
                val other = change(proposal.copy(text = "Pause courte", pauses = null))
                other.steps.first().proposals.size shouldBe 2
                val chosen = other.steps.first().proposals.last()
                val approve = WorkshopChange("approve", f.first, base = base, id = chosen.id)
                val publish = approve.copy(action = "publish")
                shouldThrow<GroupDenied> { change(approve, 3) }
                shouldThrow<GroupConflict> { change(publish) }
                change(approve)
                shouldThrow<GroupDenied> { change(publish, 3) }
                val result = change(publish)
                result.steps.last() shouldBe page.steps.last()
                result.steps.first().apply {
                    version shouldBe 2
                    history.single().version shouldBe 1
                    comments.single().text shouldBe "Virage"
                    current.pauses shouldBe listOf(0, 20, 0)
                    (current.journey != f.alternative) shouldBe true
                }
                shouldThrow<GroupConflict> { change(publish) }
                store.gpx(f.event, 2, f.first, 1).decodeToString().contains("5.1") shouldBe true
                store.gpx(f.event, 2, f.first, 2).decodeToString().contains("5.3") shouldBe true
                val restore = WorkshopChange("restore", f.first, version = 1, base = result.steps.first().base, text = "Repli")
                change(restore).steps.first().proposals.first().state shouldBe "pending"
                transaction { exec("UPDATE events SET status=5 WHERE id_event=${f.event}") }
                shouldThrow<GroupConflict> { change(restore) }
            } finally {
                root.deleteRecursively()
            }
        }
    }

    test("dated observations, idempotent upload, permissions, rehearsal and anonymous next edition") {
        onPremiseTestApp { client ->
            startApplication()
            val f = fixture()
            val path = "/api/events/${f.event}/workshop"
            val owner = UserStore.user1
            val rider = UserStore.user2
            suspend fun edit(change: WorkshopChange, who: Pair<Int, String> = owner) = client.post(path) {
                auth(who)
                contentType(ContentType.Application.Json)
                setBody(change)
            }
            client.get(path) { auth(UserStore.user3) }.status shouldBe HttpStatusCode.Forbidden
            val page = client.get(path) { auth(owner) }.workshop()
            val now = System.currentTimeMillis()
            val note = WorkshopChange("observe", f.first, kind = "mud", activity = "gravel", observed = now - 40L * 86400000,
                point = listOf(5.1, 45.3), text = "Boue", clientId = "point-42")
            val old = edit(note, rider).workshop().notes.single()
            old.source shouldBe "terrain"
            old.at shouldBe note.observed
            (old.expires < now) shouldBe true
            edit(note, rider).workshop().notes.single() shouldBe old
            val corrected = WorkshopChange("update", id = old.id, revision = old.revision, kind = "mud", resolved = true, text = "Sec")
            val fresh = edit(corrected).workshop().notes.single()
            fresh.id shouldBe old.id
            fresh.activity shouldBe "gravel"
            fresh.source shouldBe "club"
            fresh.resolved shouldBe true
            fresh.text shouldBe "Sec"
            (fresh.at >= now && fresh.expires > now) shouldBe true
            edit(corrected).status shouldBe HttpStatusCode.Conflict
            edit(note, rider).workshop().notes.size shouldBe 1
            // A late upload from the field keeps the original observation date.
            val notes = edit(note.copy(clientId = "point-43", activity = "mtb"), rider).workshop().notes
            notes.size shouldBe 2
            notes.first() shouldBe fresh
            notes.last().source shouldBe "terrain"
            notes.last().at shouldBe note.observed
            notes.last() shouldBe old.copy(id = notes.last().id, activity = "mtb")
            edit(note.copy(clientId = "point-44", activity = "other"), rider).status shouldBe HttpStatusCode.BadRequest
            val simulate = WorkshopChange("simulate", groups = listOf(TrialGroup("A", 0, 20, 10, 0), TrialGroup("B", 15, 15, 40, 25)))
            edit(simulate, rider).status shouldBe HttpStatusCode.Forbidden
            val runs = edit(simulate).body<Simulation>().groups
            runs.first().legs.first().warning!!.contains("Ravitaillement") shouldBe true
            runs.last().legs.first().warning!!.contains("Regroupement") shouldBe true
            client.get(path) { auth(owner) }.workshop().start shouldBe page.start
            transaction {
                exec("UPDATE events SET status=4 WHERE id_event=${f.event}")
                exec("INSERT INTO expenses(name,amount,event) VALUES('Repas',4700,${f.event})")
                exec("""WITH ride AS (
                    INSERT INTO users_journeys("user",event,event_journey_step,journey,total_distance,total_time)
                    VALUES(3,${f.event},${f.first},'private-member-track',17000,3000) RETURNING id_user_journey
                ) INSERT INTO event_participation_step_journeys(event_participation,event_journey_step,journey)
                    SELECT p.id_participation,${f.first},ride.id_user_journey FROM event_participations p,ride
                    WHERE p.event=${f.event} AND p."user"=3""")
            }
            val next = WorkshopChange("next", start = now + 86400000, useBudget = true, useDuration = true)
            edit(next, rider).status shouldBe HttpStatusCode.Forbidden
            val result = edit(next).workshop()
            result.report!!.covered shouldBe 1
            result.report.total shouldBe 2
            result.report.steps.first().lines shouldBe emptyList()
            val draft = client.get("/api/events/${result.draft}/workshop") { auth(owner) }.workshop()
            draft.phase shouldBe EEventStatus.Pending
            draft.notes.size shouldBe 0
            draft.members.map { it.id } shouldBe listOf(2)
            draft.steps.size shouldBe 2
            transaction {
                exec("SELECT budget FROM events WHERE id_event=${result.draft}") { it.next(); it.getInt(1) shouldBe 4700 }
            }
        }
    }

    test("rehearsing two departures with the same name preserves their assigned legs after renaming") {
        onPremiseTestApp { client ->
            startApplication()
            val f = fixture()
            val path = "/api/events/${f.event}"
            val owner = UserStore.user1
            val start = client.get("$path/workshop") { auth(owner) }.workshop().start
            suspend fun branch(version: Int, step: Int, lead: Int) = client.patch("$path/group/coordination") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(CoordinationChange(version, "branch", name = "Départ", kind = "summit", step = step,
                    pace = "easy", depart = start, meeting = "Col", at = start + 120000, lead = lead))
            }
            branch(0, f.first, 2).status shouldBe HttpStatusCode.OK
            branch(1, f.second, 3).status shouldBe HttpStatusCode.OK
            suspend fun run(groups: List<TrialGroup>? = null) = client.post("$path/workshop") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(WorkshopChange("simulate", groups = groups))
            }.body<Simulation>().groups
            val groups = run()
            groups.map { it.name }.distinct().size shouldBe 2
            groups.map { it.legs.single().step } shouldBe listOf(f.first, f.second)
            val shifted = run(listOf(groups.first().copy(name = "Pionniers", offset = 5), groups.last()))
            shifted.last() shouldBe groups.last()
            shifted.first().legs.single().start shouldBe start + 300000
            shifted.first().legs.single().warning!!.contains("Rendez-vous manqué") shouldBe true
        }
    }

    test("field photos stay private and reject metadata and format mismatches") {
        onPremiseTestApp { client ->
            startApplication()
            val f = fixture()
            val path = "/api/events/${f.event}/workshop"
            val jpeg = ByteArrayOutputStream().use {
                ImageIO.write(BufferedImage(5, 5, BufferedImage.TYPE_INT_RGB), "jpg", it)
                it.toByteArray()
            }
            suspend fun upload(bytes: ByteArray, media: String = "photo") = client.post(path) {
                auth(UserStore.user2)
                contentType(ContentType.Application.Json)
                setBody(WorkshopChange("observe", f.first, kind = "works", activity = "gravel",
                    media = media, payload = Base64.getEncoder().encodeToString(bytes)))
            }
            val metadata = jpeg.copyOf().apply { this[3] = 0xe1.toByte() }
            upload(metadata).status shouldBe HttpStatusCode.BadRequest
            upload(jpeg, "audio").status shouldBe HttpStatusCode.BadRequest
            val note = upload(jpeg).workshop().notes.single()
            note.media shouldBe "photo"
            val url = "$path/media/${note.id}"
            client.get(url) { auth(UserStore.user3) }.status shouldBe HttpStatusCode.Forbidden
            val photo = client.get(url) { auth(UserStore.user1) }
            photo.status shouldBe HttpStatusCode.OK
            photo.contentType() shouldBe ContentType.Image.JPEG
            photo.body<ByteArray>().contentEquals(jpeg) shouldBe true
        }
    }
})
