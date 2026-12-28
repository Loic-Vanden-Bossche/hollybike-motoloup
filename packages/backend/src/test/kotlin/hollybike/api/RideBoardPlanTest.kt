package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.group.*
import hollybike.api.stores.EventStore
import hollybike.api.stores.UserStore
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection

private val route = PlanTrack(
    listOf(listOf(5.0, 45.0, 0.0), listOf(5.01, 45.0, 790.0), listOf(5.02, 45.0, 1580.0)),
    listOf(
        PlanStop("Départ", "via", 0.0, 0, 0, 0),
        PlanStop("Café", "food", 790.0, 10, 70, 670),
        PlanStop("Arrivée", "via", 1580.0, 0, 740, 740),
    ),
    PlanNavigation(true, false, listOf(PlanMark(600.0, "D4", false))),
)

class RideBoardPlanTest : FunSpec({
    test("guidance only accepts finite, bounded, ordered traces") {
        route.validate()
        val a = route.points.first()
        for (points in listOf(
            emptyList(), listOf(a), listOf(a, listOf(5.01, 45.0)),
            listOf(a, listOf(5.0, 45.0, 790.0)), listOf(a, listOf(181.0, 45.0, 2.0)),
            listOf(a, listOf(5.0, 86.0, 2.0)), listOf(a, listOf(5.1, 45.0, 0.0)),
            listOf(a, listOf(5.1, 45.0, Double.NaN)), route.points.reversed(), List(30001) { a },
        )) shouldThrow<IllegalArgumentException> { PlanTrack(points, emptyList()).validate() }
    }

    test("route schedule, stops and junctions respect the measured track") {
        val cafe = route.schedule[1]
        for (stop in listOf(
            cafe.copy(arrival = 69), cafe.copy(pause = -1), cafe.copy(departure = 669),
            cafe.copy(kind = "hotel"), cafe.copy(meters = 0.0), cafe.copy(meters = 1690.0),
            cafe.copy(name = "a".repeat(81)), cafe.copy(name = "a\u0000b"),
        )) shouldThrow<IllegalArgumentException> {
            route.copy(schedule = listOf(route.schedule.first(), stop, route.schedule.last())).validate()
        }
        shouldThrow<IllegalArgumentException> {
            route.copy(navigation = PlanNavigation(false, false, listOf(PlanMark(2000.0, "D5", false)))).validate()
        }
    }
})

class RideBoardPlanApiTest : IntegrationSpec({
    test("download, publish, opt in and withdraw a specific version without changing the route") {
        onPremiseTestApp { client ->
            val owner = UserStore.user1
            val rider = UserStore.user2
            val path = "/api/events/${EventStore.event2Asso1User1.id}/group/board"
            suspend fun edit(action: BoardChange, who: Pair<Int, String> = owner) = client.patch(path) {
                auth(who)
                contentType(ContentType.Application.Json)
                setBody(action)
            }
            client.get(path) { auth(owner) }.status shouldBe HttpStatusCode.OK
            val step = transaction {
                (connection.connection as Connection).prepareStatement("""
                    WITH route AS (
                        INSERT INTO journeys(name,creator,association)
                        SELECT 'Crêtes',owner,association FROM events WHERE id_event=2 RETURNING id_journey
                    )
                    INSERT INTO event_journey_steps(event,journey,position)
                    SELECT 2,id_journey,1 FROM route RETURNING id_event_journey_step
                """).use { query ->
                    query.executeQuery().use { rows ->
                        check(rows.next())
                        rows.getInt(1)
                    }
                }
            }
            suspend fun download(version: Int, who: Pair<Int, String> = rider) =
                client.get("$path/plan/$step/$version") { auth(who) }
            val prepare = BoardChange("preparePlan", step = step, version = 0, track = route,
                meeting = "Parking du col", extraSeconds = -100, extraMeters = 55)
            edit(prepare, rider).status shouldBe HttpStatusCode.Forbidden
            edit(prepare.copy(step = -1)).status shouldBe HttpStatusCode.Conflict
            edit(prepare.copy(meeting = " ")).status shouldBe HttpStatusCode.BadRequest
            edit(prepare.copy(track = route.copy(points = emptyList()))).status shouldBe HttpStatusCode.BadRequest
            edit(prepare).body<RideBoard>().plans.single().apply {
                version shouldBe 1
                state shouldBe "prepared"
                pauses shouldBe 1
                extraSeconds shouldBe -100
            }
            edit(prepare).status shouldBe HttpStatusCode.Conflict
            download(1, UserStore.admin1).status shouldBe HttpStatusCode.Forbidden
            download(1).body<PlanTrack>() shouldBe route
            val confirm = BoardChange("confirmPlan", step = step, version = 1)
            val publish = confirm.copy(action = "publishPlan")
            edit(confirm).status shouldBe HttpStatusCode.Conflict
            edit(publish, rider).status shouldBe HttpStatusCode.Forbidden
            edit(publish).body<RideBoard>().plans.single().state shouldBe "published"
            edit(confirm).status shouldBe HttpStatusCode.OK
            edit(confirm, rider).status shouldBe HttpStatusCode.OK
            edit(confirm, rider).body<RideBoard>().plans.single().confirmed.toSet() shouldBe setOf(owner.id, rider.id)
            edit(prepare.copy(version = 1)).body<RideBoard>().plans.single().confirmed.isEmpty() shouldBe true
            download(1).status shouldBe HttpStatusCode.Conflict
            edit(confirm).status shouldBe HttpStatusCode.Conflict
            edit(publish.copy(version = 2)).status shouldBe HttpStatusCode.OK
            edit(confirm.copy(version = 2), rider).status shouldBe HttpStatusCode.OK
            val withdraw = BoardChange("withdrawPlan", step = step, version = 2)
            edit(withdraw, rider).status shouldBe HttpStatusCode.Forbidden
            edit(withdraw).body<RideBoard>().plans.single().apply {
                version shouldBe 3
                state shouldBe "withdrawn"
                confirmed.isEmpty() shouldBe true
            }
            download(2).status shouldBe HttpStatusCode.Conflict
            download(3).status shouldBe HttpStatusCode.Conflict
            edit(prepare.copy(version = 3)).status shouldBe HttpStatusCode.OK
            transaction { (connection.connection as Connection).invalidateRidePlans(step = step) }
            download(4).status shouldBe HttpStatusCode.Conflict
            val card = client.get(path) { auth(rider) }.body<RideBoard>()
            card.steps.single().id shouldBe step
            card.plans.single().version shouldBe 5
            transaction { exec("DELETE FROM event_journey_steps WHERE id_event_journey_step=$step") }
            client.get(path) { auth(rider) }.body<RideBoard>().plans.isEmpty() shouldBe true
        }
    }
})
