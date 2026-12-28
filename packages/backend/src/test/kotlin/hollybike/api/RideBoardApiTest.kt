package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.group.*
import hollybike.api.stores.EventStore
import hollybike.api.stores.UserStore
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import kotlinx.coroutines.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction

class RideBoardApiTest : IntegrationSpec({
    test("audience, private acknowledgments, polls, moderation and leaving a ride") {
        onPremiseTestApp { client ->
            val owner = UserStore.user1
            val rider = UserStore.user2
            val guest = UserStore.admin1
            val event = EventStore.event2Asso1User1.id
            val path = "/api/events/$event"
            suspend fun load(who: Pair<Int, String> = owner, id: Int = event) =
                client.get("/api/events/$id/group/board") { auth(who) }
            suspend fun change(input: BoardChange, who: Pair<Int, String> = owner) =
                client.patch("$path/group/board") {
                    auth(who)
                    contentType(ContentType.Application.Json)
                    setBody(input)
                }
            fun notices(user: Int) = transaction {
                exec("""SELECT count(*) FROM notifications WHERE "user"=$user AND data LIKE '%BoardNotification%'""") {
                    it.next()
                    it.getInt(1)
                }
            }
            load(UserStore.user3).status shouldBe HttpStatusCode.Forbidden
            load(guest).status shouldBe HttpStatusCode.Forbidden
            for (id in listOf(1, 3, 4)) load(owner, id).status shouldBe HttpStatusCode.Forbidden
            load(rider, EventStore.event6Asso1User2.id).status shouldBe HttpStatusCode.OK
            client.post("$path/participations") { auth(guest) }.status shouldBe HttpStatusCode.Created
            client.patch("$path/group") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(GroupChange("assign", target = rider.id, duty = "rider", pace = "easy"))
            }.status shouldBe HttpStatusCode.OK

            val announcement = BoardChange("post", text = "Rendez-vous à 9 h", announcement = true,
                pace = "easy", required = true, pinned = true, options = listOf("Café", "Thé"))
            change(announcement, rider).status shouldBe HttpStatusCode.Forbidden
            change(announcement.copy(text = " ")).status shouldBe HttpStatusCode.BadRequest
            val first = change(announcement).body<RideBoard>().posts.single()
            notices(rider.id) shouldBe 1
            notices(guest.id) shouldBe 0
            load(guest).body<RideBoard>().posts.isEmpty() shouldBe true
            val confirm = BoardChange("confirm", first.id, first.version)
            change(confirm, guest).status shouldBe HttpStatusCode.Conflict
            change(confirm).status shouldBe HttpStatusCode.Forbidden
            change(confirm.copy(action = "delete"), rider).status shouldBe HttpStatusCode.Forbidden
            change(confirm.copy(action = "pin", value = false), rider).status shouldBe HttpStatusCode.Forbidden
            val remind = confirm.copy(action = "remind")
            change(remind, rider).status shouldBe HttpStatusCode.Forbidden
            change(remind).status shouldBe HttpStatusCode.OK
            change(remind).status shouldBe HttpStatusCode.Conflict
            notices(rider.id) shouldBe 2
            change(confirm, rider).body<RideBoard>().posts.single().confirmed shouldBe listOf(rider.id)
            val vote = confirm.copy(action = "vote", choice = 1)
            change(vote.copy(choice = 2), rider).status shouldBe HttpStatusCode.BadRequest
            change(vote, rider).body<RideBoard>().posts.single().choice shouldBe 1
            change(vote.copy(choice = -1), rider).body<RideBoard>().posts.single().choice shouldBe null
            change(vote, rider).status shouldBe HttpStatusCode.OK
            change(confirm.copy(action = "like", value = true), rider).status shouldBe HttpStatusCode.OK
            load().body<RideBoard>().posts.single().apply {
                choice shouldBe null
                votes shouldBe listOf(0, 1)
                likes shouldBe listOf(rider.id)
                confirmed shouldBe listOf(rider.id)
            }
            change(BoardChange("mute", value = true), rider).body<RideBoard>().muted shouldBe true
            val edit = confirm.copy(action = "edit", text = "Départ à 10 h")
            change(edit, rider).status shouldBe HttpStatusCode.Forbidden
            val results = coroutineScope { List(2) { async { change(edit).status } }.awaitAll() }
            results.toSet() shouldBe setOf(HttpStatusCode.OK, HttpStatusCode.Conflict)
            notices(rider.id) shouldBe 2
            change(confirm, rider).status shouldBe HttpStatusCode.Conflict
            load(rider).body<RideBoard>().posts.single().apply {
                confirmed.isEmpty() shouldBe true
                choice shouldBe 1
                version shouldBe 2
            }
            val chat = change(BoardChange("post", text = "Bonjour"), guest).body<RideBoard>().posts.single()
            load().body<RideBoard>().posts.map { it.id } shouldBe listOf(first.id, chat.id)
            change(BoardChange("delete", chat.id, chat.version)).status shouldBe HttpStatusCode.OK
            val all = change(announcement.copy(pace = null)).body<RideBoard>().posts.first()
            val receipt = BoardChange("confirm", all.id, all.version)
            change(receipt, rider).status shouldBe HttpStatusCode.OK
            change(receipt, guest).body<RideBoard>().posts.first().confirmed shouldBe listOf(guest.id)
            load().body<RideBoard>().posts.first().confirmed.toSet() shouldBe setOf(guest.id, rider.id)
            val before = notices(guest.id)
            change(receipt.copy(action = "remind")).status shouldBe HttpStatusCode.OK
            notices(guest.id) shouldBe before
            client.delete("$path/participations") { auth(rider) }.status shouldBe HttpStatusCode.OK
            load(rider).status shouldBe HttpStatusCode.Forbidden
            client.post("$path/participations") { auth(rider) }.status shouldBe HttpStatusCode.Created
            load(rider).body<RideBoard>().apply {
                muted shouldBe false
                posts.single().confirmed.isEmpty() shouldBe true
            }
            load().body<RideBoard>().posts.last().votes shouldBe listOf(0, 0)
        }
    }
})
