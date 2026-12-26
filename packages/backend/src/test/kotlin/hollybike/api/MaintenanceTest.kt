package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.rider.*
import hollybike.api.stores.UserStore
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.util.Base64

class MaintenanceTest : IntegrationSpec({
    test("bike counters, reminders and invoices are private, versioned and updated atomically") {
        onPremiseTestApp { client ->
            val owner = UserStore.user1
            val other = UserStore.user2
            val root = "/api/rider/maintenance"
            suspend fun garage(edit: GarageEdit) = client.post("/api/rider?garage=2") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(edit)
            }.body<Logbook>()
            suspend fun active() = client.get(root) { auth(owner) }.body<MaintenanceResult>().book
            active() shouldBe null
            val add = GarageEdit("save", spec = Motorcycle("Yamaha", "MT-07", 2021, 689, 140, 45, "SP98"))
            val photo = Base64.getEncoder().encodeToString(byteArrayOf(-1, -40, -1, -39))
            val bike = garage(add.copy(photo = photo)).bikes.single().id
            val second = garage(add).bikes.single { !it.active }.id
            val path = "$root/$bike"
            suspend fun save(change: MaintenanceChange, url: String = path, who: Pair<Int, String> = owner) =
                client.post(url) {
                    auth(who)
                    contentType(ContentType.Application.Json)
                    setBody(change)
                }
            client.get(path) { auth(other) }.status shouldBe HttpStatusCode.Forbidden
            val counter = MaintenanceChange(0, "counter", reading = 12500)
            save(counter, who = other).status shouldBe HttpStatusCode.Forbidden
            save(counter.copy(reading = -5)).status shouldBe HttpStatusCode.BadRequest
            save(counter).status shouldBe HttpStatusCode.OK
            save(counter).status shouldBe HttpStatusCode.Conflict
            transaction {
                exec("""INSERT INTO users_journeys("user", journey, rider_bike, total_distance, created_at)
                    VALUES (${owner.first},'old',$bike,8000,NOW()-interval '1 day'),
                           (${owner.first},'new',$bike,48250,NOW()+interval '1 minute'),
                           (${owner.first},'other',$second,1000,NOW()+interval '1 minute')""")
            }
            active()!!.meters shouldBe 48250L
            active()!!.reading shouldBe 12500
            val due = ServiceEntry("oil", false, km = 13000)
            val change = MaintenanceChange(1, "save", entry = due)
            for (bad in listOf(due.copy(kind = "unknown"), due.copy(km = null), due.copy(date = "2026-02-30"),
                due.copy(km = -1), due.copy(done = true), due.copy(note = "a".repeat(501)))) {
                save(change.copy(entry = bad)).status shouldBe HttpStatusCode.BadRequest
            }
            val row = save(change).body<MaintenanceResult>().book!!.rows.single()
            active()!!.rows.single() shouldBe row
            val done = due.copy(done = true, date = "2025-01-21", km = 12555, cents = 14500)
            val pdf = Base64.getEncoder().encodeToString("%PDF-1.6\nTest\n%%EOF".toByteArray())
            val finish = MaintenanceChange(2, "save", row.id, entry = done, invoice = pdf, next = due)
            save(finish.copy(invoice = "AAAAAAAAAAAA")).status shouldBe HttpStatusCode.BadRequest
            save(finish.copy(next = due.copy(km = 12000))).status shouldBe HttpStatusCode.BadRequest
            active()!!.rows.single() shouldBe row
            val stored = save(finish).body<MaintenanceResult>().book!!
            stored.rows.size shouldBe 2
            active()!!.rows.single().entry shouldBe due
            val bill = "$path/invoice/${row.id}"
            client.get(bill) { auth(other) }.status shouldBe HttpStatusCode.Forbidden
            client.get("$root/$second/invoice/${row.id}") { auth(owner) }.status shouldBe HttpStatusCode.Forbidden
            val edit = MaintenanceChange(3, "save", row.id, entry = done.copy(note = "Garage"))
            save(edit.copy(revision = 0), "$root/$second").status shouldBe HttpStatusCode.Forbidden
            save(edit).status shouldBe HttpStatusCode.OK
            val document = client.get(bill) { auth(owner) }
            document.headers[HttpHeaders.CacheControl] shouldBe "no-store"
            document.body<Invoice>() shouldBe Invoice("pdf", pdf)
            val archived = garage(GarageEdit("archive", bike))
            archived.bikes.single { it.archived }.photo shouldBe photo
            archived.bikes.single { it.archived }.services shouldBe 2
            archived.records.count { it.bike == bike } shouldBe 2
            active() shouldBe null
            client.get(bill) { auth(owner) }.body<Invoice>() shouldBe Invoice("pdf", pdf)
            client.post("/api/rider?garage=2") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(GarageEdit("select", bike))
            }.status shouldBe HttpStatusCode.BadRequest
            client.post("/api/rider?garage=2") {
                auth(other)
                contentType(ContentType.Application.Json)
                setBody(GarageEdit("restore", bike))
            }.status shouldBe HttpStatusCode.Forbidden
            garage(GarageEdit("archive", second))
            val minimal = Motorcycle("Honda", "CB500F")
            val current = garage(GarageEdit("save", spec = minimal)).bikes.single { it.active }
            current.spec shouldBe minimal
            client.get("/api/rider") { auth(owner) }.body<Logbook>().bikes shouldBe emptyList()
            val restored = garage(GarageEdit("restore", bike))
            restored.bikes.single { it.active } shouldBe current
            restored.bikes.single { it.id == bike }.archived shouldBe false
            client.get("/api/rider") { auth(owner) }.body<Logbook>().bikes.single().id shouldBe bike
            garage(GarageEdit("select", bike))
            client.get(path) { auth(owner) }.body<MaintenanceResult>().book!!.rows.size shouldBe 2
            client.get(bill) { auth(owner) }.body<Invoice>() shouldBe Invoice("pdf", pdf)
            save(edit.copy(revision = 4, invoice = "")).status shouldBe HttpStatusCode.OK
            client.get(bill) { auth(owner) }.status shouldBe HttpStatusCode.Forbidden
            save(MaintenanceChange(5, "delete", row.id)).body<MaintenanceResult>().book!!.rows.size shouldBe 1
            garage(GarageEdit("delete", bike))
            active() shouldBe null
            client.get(path) { auth(owner) }.status shouldBe HttpStatusCode.Forbidden
        }
    }
})
