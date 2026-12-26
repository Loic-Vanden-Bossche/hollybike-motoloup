package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.group.GroupChange
import hollybike.api.services.waitlist.*
import hollybike.api.stores.EventStore
import hollybike.api.stores.UserStore
import hollybike.api.types.event.TEventPartial
import hollybike.api.types.event.participation.TCreateParticipations
import hollybike.api.types.lists.TLists
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import kotlinx.coroutines.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection

class WaitlistTest : IntegrationSpec({
    test("atomic capacity, passenger pairing, private offers, reminders and exceptions") {
        onPremiseTestApp { client ->
            val owner = UserStore.user2
            val a = UserStore.user1
            val b = UserStore.admin1
            val event = EventStore.event6Asso1User2.id
            val path = "/api/events/$event"
            suspend fun card(who: Pair<Int, String>) = client.get("/api/events/future?page=0&per_page=50") {
                auth(who)
            }.body<TLists<TEventPartial>>().data.single { it.id == event }
            suspend fun agenda(
                who: Pair<Int, String>, options: String = "&include_waitlist=true", page: Int = 0, size: Int = 50
            ) = client.get("/api/events/participating?page=$page&per_page=$size$options") {
                auth(who)
            }.body<TLists<TEventPartial>>()
            suspend fun edit(change: WaitChange, who: Pair<Int, String> = owner) = client.post("$path/waitlist") {
                auth(who)
                contentType(ContentType.Application.Json)
                setBody(change)
            }
            suspend fun status(who: Pair<Int, String> = owner) = client.get("$path/waitlist") { auth(who) }.body<WaitStatus>()
            suspend fun join(who: Pair<Int, String>, query: String = "") = client.post("$path/participations$query") {
                auth(who)
            }
            suspend fun leave(who: Pair<Int, String>) = client.delete("$path/participations") { auth(who) }
            fun tick() = transaction { collectNotices(connection.connection as Connection, event) }
            client.get("$path/waitlist") { auth(UserStore.user4) }.status shouldBe HttpStatusCode.Forbidden
            val limits = WaitChange("limits", people = 1, bikes = 1, minutes = 60, version = 0)
            edit(limits, a).status shouldBe HttpStatusCode.Forbidden
            edit(limits.copy(minutes = 0)).status shouldBe HttpStatusCode.BadRequest
            edit(limits).body<WaitStatus>().registered shouldBe 1
            edit(limits).status shouldBe HttpStatusCode.Conflict
            join(a).status shouldBe HttpStatusCode.Conflict
            val queue = WaitChange("queue")
            val first = edit(queue, a).body<WaitStatus>().mine!!
            first.position shouldBe 1
            edit(queue, a).status shouldBe HttpStatusCode.Conflict
            val second = edit(queue, b).body<WaitStatus>().mine!!
            second.position shouldBe 2
            status(a).queue.isEmpty() shouldBe true
            status().queue.size shouldBe 2
            edit(WaitChange("withdraw", request = second.id), a).status shouldBe HttpStatusCode.Forbidden
            edit(WaitChange("first", request = second.id), a).status shouldBe HttpStatusCode.Forbidden
            edit(WaitChange("first", request = second.id)).body<WaitStatus>().queue.first().id shouldBe second.id
            val two = limits.copy(people = 2, bikes = 2, version = 1)
            edit(two).body<WaitStatus>().held shouldBe 1
            val initialDeadline = status(b).mine!!.deadline!!
            initialDeadline shouldBe status().queue.first().deadline
            card(owner).callerRegistration shouldBe "joined"
            card(a).apply {
                callerRegistration shouldBe "waiting"
                offerDeadline shouldBe null
            }
            card(b).apply {
                callerRegistration shouldBe "offered"
                offerDeadline shouldBe initialDeadline
            }
            val own = agenda(b)
            own.data.first().id shouldBe event
            own.data.first().offerDeadline shouldBe initialDeadline
            own.data.count { it.id == event } shouldBe 1
            own.totalData shouldBe agenda(b, "").totalData + 1
            agenda(a).data.single { it.id == event }.callerRegistration shouldBe "waiting"
            agenda(owner, "&include_waitlist=true&participant_id=eq:${a.first}").data.any { it.id == event } shouldBe false
            agenda(owner, "&include_waitlist=true&participant_id=eq:${b.first}").data.any { it.id == event } shouldBe false
            join(a, "?offer=${second.id}").status shouldBe HttpStatusCode.Conflict
            join(b).status shouldBe HttpStatusCode.Conflict
            client.post("$path/participations/add-users") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(TCreateParticipations(listOf(a.first)))
            }.status shouldBe HttpStatusCode.Conflict
            edit(limits.copy(version = 2)).status shouldBe HttpStatusCode.Conflict
            val extended = edit(WaitChange("extend", request = second.id)).body<WaitStatus>()
            (extended.queue.first().deadline!! > extended.now + 3600000) shouldBe true
            tick().single().user shouldBe b.first
            tick().isEmpty() shouldBe true
            transaction { exec("UPDATE event_waitlist SET remind_at=0 WHERE id=${second.id}") }
            val pushes = coroutineScope { List(2) { async(Dispatchers.IO) { tick() } }.awaitAll().flatten() }
            pushes.single().notice.message.startsWith("Rappel") shouldBe true
            transaction { exec("UPDATE event_waitlist SET deadline=0 WHERE id=${second.id}") }
            card(b).callerRegistration shouldBe null
            agenda(b).data.any { it.id == event } shouldBe false
            join(b, "?offer=${second.id}").status shouldBe HttpStatusCode.Conflict
            tick().single().user shouldBe a.first
            val offeredPage = agenda(a, size = 1)
            offeredPage.data.single().id shouldBe event
            offeredPage.data.single().callerRegistration shouldBe "offered"
            val nextPage = agenda(a, page = 1, size = 1)
            nextPage.totalData shouldBe offeredPage.totalData
            (nextPage.data.single().id == event) shouldBe false
            join(a, "?offer=${first.id}").status shouldBe HttpStatusCode.Created
            card(a).callerRegistration shouldBe "joined"
            status().queue.isEmpty() shouldBe true
            edit(queue, b).status shouldBe HttpStatusCode.OK
            leave(a).status shouldBe HttpStatusCode.OK
            val offer = status(b).mine!!
            (offer.deadline != null) shouldBe true
            edit(WaitChange("withdraw", request = offer.id), b).status shouldBe HttpStatusCode.OK
            val oneBike = two.copy(bikes = 1, version = 2)
            edit(oneBike).status shouldBe HttpStatusCode.OK
            join(a, "?pilot=${owner.first}").status shouldBe HttpStatusCode.Conflict
            edit(WaitChange("seat", open = true)).status shouldBe HttpStatusCode.OK
            edit(queue, a).status shouldBe HttpStatusCode.OK
            val passenger = edit(queue.copy(pilot = owner.first), b).body<WaitStatus>()
            passenger.held shouldBe 1
            passenger.heldBikes shouldBe 0
            status().canOfferSeat shouldBe false
            edit(WaitChange("seat", open = false)).status shouldBe HttpStatusCode.Conflict
            join(b, "?offer=${passenger.mine!!.id}").status shouldBe HttpStatusCode.Created
            status().motorcycles shouldBe 1
            status().registered shouldBe 2
            client.patch("$path/group") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(GroupChange("assign", target = b.first, pace = "main", duty = "rider"))
            }.status shouldBe HttpStatusCode.Conflict
            leave(b).status shouldBe HttpStatusCode.OK
            val waiting = status().queue.single()
            waiting.deadline shouldBe null
            edit(WaitChange("remove", request = waiting.id)).status shouldBe HttpStatusCode.OK
            edit(two.copy(version = 3)).status shouldBe HttpStatusCode.OK
            val results = coroutineScope { listOf(a,b).map { async { join(it).status } }.awaitAll() }
            results.toSet() shouldBe setOf(HttpStatusCode.Created, HttpStatusCode.Conflict)
            status().registered shouldBe 2
            val joined = if (results.first() == HttpStatusCode.Created) a else b
            val pending = if (joined == a) b else a
            edit(queue, pending).status shouldBe HttpStatusCode.OK
            transaction { exec("UPDATE events SET start_date_time=NOW()+interval '10 minutes' WHERE id_event=$event") }
            leave(joined).status shouldBe HttpStatusCode.OK
            val last = status(pending)
            val ticket = requireNotNull(last.mine)
            ticket.deadline shouldBe last.start
            edit(WaitChange("extend", request = ticket.id)).status shouldBe HttpStatusCode.Conflict
            client.patch("$path/cancel") { auth(owner) }.status shouldBe HttpStatusCode.OK
            tick().isEmpty() shouldBe true
            status(pending).mine shouldBe null
            join(pending, "?offer=${ticket.id}").status shouldBe HttpStatusCode.Forbidden
        }
    }
})
