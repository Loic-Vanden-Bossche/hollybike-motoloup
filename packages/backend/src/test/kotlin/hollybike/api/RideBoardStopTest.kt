package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.group.*
import hollybike.api.stores.EventStore
import hollybike.api.stores.UserStore
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import kotlinx.coroutines.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction

class RideBoardStopTest : FunSpec({
    test("only officers in the same pace can mark a fellow rider unless organizing") {
        val rider = RideMember(1, "Nina", false, "easy", "rider", null, "pending", null, null, null)
        val other = rider.copy(id = 2)
        rider.canMark(rider) shouldBe true
        rider.canMark(other) shouldBe false
        for (role in listOf("lead", "sweep")) {
            rider.copy(duty = role).canMark(other) shouldBe true
            rider.copy(duty = role).canMark(other.copy(pace = "main")) shouldBe false
        }
        rider.copy(organizer = true).canMark(other.copy(pace = "main")) shouldBe true
    }
})

class RideBoardStopApiTest : IntegrationSpec({
    test("roll calls bind one stop to this event and never overwrite newer responses") {
        onPremiseTestApp { client ->
            val owner = UserStore.user1
            val rider = UserStore.user2
            val event = EventStore.event2Asso1User1.id
            val path = "/api/events/$event/group"
            suspend fun edit(action: BoardChange, who: Pair<Int, String> = owner, id: Int = event) =
                client.patch("/api/events/$id/group/board") {
                    auth(who)
                    contentType(ContentType.Application.Json)
                    setBody(action)
                }
            val open = BoardChange("startStop", text = "Pause déjeuner")
            edit(open, rider, EventStore.event6Asso1User2.id).status shouldBe HttpStatusCode.Forbidden
            edit(open, rider).status shouldBe HttpStatusCode.Forbidden
            edit(open.copy(text = "x".repeat(101))).status shouldBe HttpStatusCode.BadRequest
            edit(open.copy(step = -1)).status shouldBe HttpStatusCode.Conflict
            transaction {
                exec("""
                    WITH route AS (
                        INSERT INTO journeys(name,creator,association)
                        SELECT 'Crêtes',owner,association FROM events WHERE id_event=$event RETURNING id_journey
                    )
                    INSERT INTO event_journey_steps(event,journey,position)
                    SELECT $event,id_journey,1 FROM route
                """)
            }
            val step = client.get("$path/board") { auth(owner) }.body<RideBoard>().steps.single()
            step.name shouldBe "Crêtes"
            val stop = edit(open.copy(step = step.id)).body<RideBoard>().stops.single()
            stop.step shouldBe step.id
            stop.closed shouldBe false
            edit(open).status shouldBe HttpStatusCode.Conflict
            val mark = BoardChange("mark", id = stop.id, target = owner.id, state = "pending", version = 0)
            edit(mark, rider).status shouldBe HttpStatusCode.Forbidden
            edit(mark.copy(state = "bad")).status shouldBe HttpStatusCode.BadRequest
            val mine = mark.copy(target = rider.id, state = "meet")
            edit(mine, rider).body<RideBoard>().stops.single().marks.single() shouldBe StopMark(rider.id, "meet", 1)
            edit(mine).status shouldBe HttpStatusCode.Conflict
            suspend fun assign(pace: String) = client.patch(path) {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(GroupChange("assign", target = rider.id, duty = "sweep", pace = pace))
            }
            assign("easy").status shouldBe HttpStatusCode.OK
            edit(mark, rider).status shouldBe HttpStatusCode.Forbidden
            assign("main").status shouldBe HttpStatusCode.OK
            edit(mark, rider).body<RideBoard>().stops.single().marks.size shouldBe 2
            val results = coroutineScope {
                listOf("here", "left").map { async { edit(mark.copy(state = it, version = 1), rider).status } }.awaitAll()
            }
            results.toSet() shouldBe setOf(HttpStatusCode.OK, HttpStatusCode.Conflict)
            val close = BoardChange("endStop", stop.id)
            edit(close, rider).status shouldBe HttpStatusCode.Forbidden
            edit(close).body<RideBoard>().stops.single().closed shouldBe true
            edit(close).status shouldBe HttpStatusCode.Conflict
            edit(mine.copy(version = 1)).status shouldBe HttpStatusCode.Conflict
            val stops = edit(open).body<RideBoard>().stops
            stops.size shouldBe 2
            stops.first().marks.isEmpty() shouldBe true
            stops.last().marks.single { it.member == owner.id }.version shouldBe 2
        }
    }
})
