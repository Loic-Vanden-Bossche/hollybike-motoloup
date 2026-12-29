package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.AllocatedExpense
import hollybike.api.services.ExpenseSharing
import hollybike.api.services.travel.*
import hollybike.api.services.trip.*
import hollybike.api.services.voyage.*
import hollybike.api.stores.EventStore
import hollybike.api.stores.UserStore
import hollybike.api.types.expense.*
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.client.statement.*
import io.ktor.http.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.time.LocalDate
import java.time.ZoneOffset
import java.util.Base64
import kotlin.time.Clock

private fun itinerary(event: Int): TripDay {
    transaction { exec("UPDATE events SET start_date_time=NOW()+interval '1 hour',end_date_time=NOW()+interval '4 days',status=2 WHERE id_event=$event") }
    val date = LocalDate.now(ZoneOffset.UTC).plusDays(2)
    val time = date.atTime(8, 0).toInstant(ZoneOffset.UTC).toEpochMilli()
    val day = TripDay(date.toString(), "Au refuge", time, time + 12 * 3600000, 0, 0)
    return TripStore(transaction { db }).plan(event, UserStore.user1.id, TripChange(0, day.date, day)).days.single().identified()
}

class TravelTest : IntegrationSpec({
    test("a pending payment cannot create a reverse debt if a late bill reduces the balance") {
        val members = listOf(ExpenseMember(1,"A",true), ExpenseMember(2,"B",true))
        val dinner = AllocatedExpense(1,"Dinner",6000, ExpenseSplit("individual", 2, listOf(ExpenseShare(1,6000))))
        val train = AllocatedExpense(2,"Train",5000, ExpenseSplit("individual", 1, listOf(ExpenseShare(2,5000))))
        val payment = Payment(1,1,2,2500,100,null)
        fun bill(p: Payment) = ExpenseSharing.statement(1, false, members, listOf(dinner,train), listOf(p))
        bill(payment).net shouldBe -1000L
        bill(payment).suggestions.isEmpty() shouldBe true
        bill(payment.copy(received = 110)).suggestions shouldBe listOf(Transfer(2,1,1500))
    }

    test("a private file never enters a group folder and stale versions cannot be read") {
        onPremiseTestApp { client ->
            startApplication()
            val event = EventStore.event2Asso1User1.id
            val day = itinerary(event)
            val path = "/api/events/$event/voyage/documents"
            suspend fun change(c: DocumentChange, manager: Boolean = false) = client.post(path) {
                auth(if (manager) UserStore.user1 else UserStore.user2)
                contentType(ContentType.Application.Json)
                setBody(c)
            }
            val payload = Base64.getEncoder().encodeToString("Billet nominatif".toByteArray())
            val create = DocumentChange("put", day = day.id, title = "Train", kind = "ticket", format = "text", content = payload)
            change(create.copy(shared = true)).status shouldBe HttpStatusCode.Forbidden
            val ticket = change(create).body<Folder>().items.single()
            val fetch = DocumentChange("fetch", id = ticket.id, updated = ticket.updated)
            change(fetch, true).status shouldBe HttpStatusCode.Forbidden
            change(fetch).body<Folder>().content shouldBe payload
            change(create.copy(id = ticket.id, updated = ticket.updated, title = "Quai B")).status shouldBe HttpStatusCode.OK
            change(fetch).status shouldBe HttpStatusCode.Conflict
            val group = change(create.copy(shared = true), true).body<Folder>().items.single()
            val groupRequest = DocumentChange("fetch", id = group.id, updated = group.updated)
            change(groupRequest).body<Folder>().content shouldBe payload
            change(groupRequest.copy(action = "remove")).status shouldBe HttpStatusCode.Forbidden
            change(groupRequest.copy(action = "remove"), true).status shouldBe HttpStatusCode.OK
            change(groupRequest).status shouldBe HttpStatusCode.Forbidden
        }
    }

    test("an anonymous arrival has no default position and cannot be reopened after revocation or expiry") {
        onPremiseTestApp { client ->
            startApplication()
            val event = EventStore.event2Asso1User1.id
            val day = itinerary(event)
            val now = System.currentTimeMillis()
            val path = "/api/events/$event/voyage/family"
            suspend fun write(c: FamilyChange) = client.post(path) {
                auth(UserStore.user2)
                contentType(ContentType.Application.Json)
                setBody(c)
            }.body<FamilyList>()
            suspend fun open(token: String) = client.post("/api/voyage/family") {
                contentType(ContentType.Application.Json)
                setBody(FamilyToken(token))
            }
            val request = FamilyChange("create", day = day.id, eta = now + 900000, expires = now + 1800000)
            val created = write(request)
            val token = created.token!!
            val link = created.links.single()
            open(token).body<Arrival>().lat shouldBe null
            open(token).bodyAsText().contains("owner") shouldBe false
            write(FamilyChange("update", id = link.id, eta = request.eta, lat = 44.1, lon = 3.2))
            open(token).body<Arrival>().lat shouldBe 44.1
            open(token).body<Arrival>().arrived shouldBe null
            val expired = FamilyStore(transaction { db }) { now + 1800000 }
            expired.publicView(token) shouldBe null
            write(FamilyChange("arrive", id = link.id))
            val arrived = open(token).body<Arrival>()
            (arrived.arrived != null && arrived.lat == null && arrived.lon == null) shouldBe true
            write(FamilyChange("revoke", id = link.id))
            open(token).status shouldBe HttpStatusCode.NotFound
        }
    }

    test("a late bill and a new guest cannot change an earlier split or erase the 25 euro receipt") {
        onPremiseTestApp { client ->
            startApplication()
            val event = EventStore.event2Asso1User1.id
            val day = itinerary(event)
            val boss = UserStore.user1
            val member = UserStore.user2
            val store = VoyageStore(transaction { db })
            val meal = Service(day = day.id, name = "Repas", kind = "meal", start = day.start + 3600000,
                end = day.finish, offset = 0, endOffset = 0, activity = "road")
            val view = store.change(event, boss.id, VoyageChange("service", store.view(event, boss.id).revision, service = meal))
            val slot = view.services.single().id
            val join = VoyageChange("join", view.revision, participation = Choice(slot, slot, listOf(slot)))
            val chosen = store.change(event, member.id, join)
            val path = "/api/events/$event/expenses"
            suspend fun bill(manager: Boolean = false) = client.get("$path/balance") {
                auth(if (manager) boss else member)
            }.body<ExpenseStatement>()
            bill(true).benefits.single().users shouldBe listOf(member.id)
            bill().benefits.isEmpty() shouldBe true
            val split = ExpenseSplit("individual", boss.id, listOf(ExpenseShare(member.id)), slot)
            suspend fun add(amount: Int) = client.post("/api/expenses") {
                auth(boss)
                contentType(ContentType.Application.Json)
                setBody(TNewExpense("Dîner", null, Clock.System.now(), amount, event, split))
            }
            add(6000).status shouldBe HttpStatusCode.Created
            store.change(event, boss.id, join.copy(revision = chosen.revision))
            bill().net shouldBe -6000L
            suspend fun change(c: PaymentChange, manager: Boolean = false) = client.post("$path/payments") {
                auth(if (manager) boss else member)
                contentType(ContentType.Application.Json)
                setBody(c)
            }
            val sent = PaymentChange("send", to = boss.id, amount = 2500, at = System.currentTimeMillis(),
                requestId = "test-transfer-001")
            val payment = change(sent).body<ExpenseStatement>().payments.single()
            val duplicate = change(sent).body<ExpenseStatement>()
            duplicate.payments.single() shouldBe payment
            duplicate.net shouldBe -6000L
            duplicate.suggestions.single().amount shouldBe 3500L
            change(sent.copy(amount = 3501, requestId = "test-transfer-002")).status shouldBe HttpStatusCode.Conflict
            val receipt = PaymentChange("receive", id = payment.id)
            change(receipt).status shouldBe HttpStatusCode.Forbidden
            change(receipt, true).body<ExpenseStatement>().net shouldBe 3500L
            change(PaymentChange("cancel", id = payment.id)).status shouldBe HttpStatusCode.Conflict
            bill().net shouldBe -3500L
            add(101).status shouldBe HttpStatusCode.Created
            bill().net shouldBe -3601L
            bill().payments.single().amount shouldBe 2500
        }
    }
})
