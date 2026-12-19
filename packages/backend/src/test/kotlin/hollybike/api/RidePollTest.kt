package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.polls.*
import hollybike.api.stores.UserStore
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.event.TEvent
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction

class RidePollTest : IntegrationSpec({
    val start = System.currentTimeMillis() + 86400000L
    val slots = listOf(PollSlot(start, start + 3600000), PollSlot(start + 86400000, start + 90000000))
    val routes = listOf(PollRide("Bauges", "easy", 1750), PollRide("Vercors", "technical", 3540))
    val question = PollQuestion("Les cols du club", slots, routes, "Rendez-vous au local")
    val owner = UserStore.user1
    val rider = UserStore.user2
    val other = UserStore.user3
    val path = "/api/ride-polls"

    test("rank exact pairings by people then members, price and date") {
        val votes = listOf(PollAnswer(listOf(0, 3)), PollAnswer(listOf(0, 3)), PollAnswer(listOf(1, 2), passenger = true))
        question.tally(votes).scores.map { it.id } shouldBe listOf(0, 3, 1, 2)
        question.tally(votes + PollAnswer(listOf(2))).scores.first() shouldBe PollScore(2, 2, 1)
        question.tally(emptyList()).scores.sumOf { it.people } shouldBe 0
    }

    test("members choose compatible combinations privately and only the owner can turn a current tally into a single draft") {
        onPremiseTestApp { client ->
            suspend fun create(input: PollQuestion) = client.post(path) {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(input)
            }
            for (bad in listOf(
                question.copy(title = " "), question.copy(slots = slots + slots), question.copy(rides = emptyList()),
                question.copy(slots = listOf(PollSlot(1, 2))), question.copy(slots = listOf(PollSlot(start, start))),
                question.copy(rides = listOf(routes.first().copy(cost = -1))),
                question.copy(rides = listOf(routes.first().copy(level = "race"))),
            )) create(bad).status shouldBe HttpStatusCode.BadRequest
            val poll = create(question).body<PollView>()
            val url = "$path/${poll.id}"
            suspend fun change(body: PollChange, who: Pair<Int, String> = owner) = client.post(url) {
                auth(who)
                contentType(ContentType.Application.Json)
                setBody(body)
            }
            suspend fun read(who: Pair<Int, String>) = client.get(url) { auth(who) }
            poll.manager shouldBe true
            poll.recommended shouldBe null
            change(PollChange("draft", selected = 0, revision = 0)).status shouldBe HttpStatusCode.BadRequest
            client.get(path) { auth(other) }.body<List<PollSummary>>().isEmpty() shouldBe true
            read(other).status shouldBe HttpStatusCode.Forbidden
            val vote = PollChange("vote", PollAnswer(listOf(0, 3), 3621, true))
            change(vote, other).status shouldBe HttpStatusCode.Forbidden
            for (bad in listOf(PollAnswer(listOf(-1)), PollAnswer(listOf(0, 0)), PollAnswer(listOf(4)),
                PollAnswer(listOf(3), 3539), PollAnswer(listOf(0), -1), PollAnswer(emptyList(), passenger = true))) {
                change(PollChange("vote", bad)).status shouldBe HttpStatusCode.BadRequest
            }
            change(vote, rider).body<PollView>().mine shouldBe vote.answer
            val visible = read(owner).body<PollView>()
            visible.mine shouldBe null
            visible.recommended shouldBe 0
            visible.tally.scores.first() shouldBe PollScore(0, 1, 1)
            client.get(path) { auth(rider) }.body<List<PollSummary>>().single().answered shouldBe true
            change(vote, rider).body<PollView>().tally.responses shouldBe 1
            change(PollChange("withdraw"), rider).body<PollView>().tally.responses shouldBe 0
            change(PollChange("vote", PollAnswer(emptyList())), rider).body<PollView>().recommended shouldBe null
            change(vote, rider)
            val latest = change(PollChange("vote", PollAnswer(listOf(3)))).body<PollView>()
            latest.recommended shouldBe 3
            val convert = PollChange("draft", selected = 3, revision = latest.revision)
            change(convert, rider).status shouldBe HttpStatusCode.Forbidden
            change(convert.copy(revision = visible.revision)).status shouldBe HttpStatusCode.Conflict
            val result = change(convert).body<PollView>()
            result.open shouldBe false
            result.selected shouldBe 3
            result.tally.responses shouldBe 2
            result.mine shouldBe null
            val eventId = requireNotNull(result.event)
            change(convert).status shouldBe HttpStatusCode.Conflict
            change(vote, rider).status shouldBe HttpStatusCode.Conflict
            read(rider).body<PollView>().event shouldBe null
            val draft = client.get("/api/events/$eventId") { auth(owner) }.body<TEvent>()
            draft.name shouldBe question.title
            draft.budget shouldBe 10620
            draft.status shouldBe EEventStatus.Pending
            draft.startDateTime.toEpochMilliseconds() shouldBe slots[1].start
            draft.endDateTime?.toEpochMilliseconds() shouldBe slots[1].finish
            draft.description!!.contains("Vercors · Technique · 35,40 €") shouldBe true
            transaction {
                exec("SELECT COUNT(*) FROM event_participations WHERE event=$eventId") { it.next(); it.getInt(1) } shouldBe 1
                exec("SELECT COUNT(*) FROM ride_poll_answers WHERE poll=${poll.id}") { it.next(); it.getInt(1) } shouldBe 0
                exec("SELECT COUNT(*) FROM events WHERE name='Les cols du club'") { it.next(); it.getInt(1) } shouldBe 1
            }
        }
    }

    test("closing without a draft freezes the tally and disables replies") {
        onPremiseTestApp { client ->
            val poll = client.post(path) {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(question)
            }.body<PollView>()
            suspend fun close(who: Pair<Int,String>) = client.post("$path/${poll.id}") {
                auth(who)
                contentType(ContentType.Application.Json)
                setBody(PollChange("close",revision = 0))
            }
            close(rider).status shouldBe HttpStatusCode.Forbidden
            val result = close(owner).body<PollView>()
            result.event shouldBe null
            result.open shouldBe false
            close(owner).status shouldBe HttpStatusCode.Conflict
        }
    }
})
