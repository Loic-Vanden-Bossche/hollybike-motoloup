package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.group.*
import hollybike.api.stores.EventStore
import hollybike.api.stores.UserStore
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction

class CoordinationApiTest : IntegrationSpec({
    test("departures use the event lock, the actual route, existing roll calls and a meal-only view") {
        onPremiseTestApp { client ->
            val owner = UserStore.user1
            val rider = UserStore.user2
            val volunteer = UserStore.admin1
            val event = EventStore.event2Asso1User1.id
            val path = "/api/events/$event"
            val group = "$path/group"
            suspend fun edit(action: CoordinationChange, who: Pair<Int, String> = owner) =
                client.patch("$group/coordination") {
                    auth(who)
                    contentType(ContentType.Application.Json)
                    setBody(action)
                }
            suspend fun board(action: BoardChange, who: Pair<Int, String> = owner) =
                client.patch("$group/board") {
                    auth(who)
                    contentType(ContentType.Application.Json)
                    setBody(action)
                }
            client.get("$group/coordination") { auth(volunteer) }.status shouldBe HttpStatusCode.Forbidden
            client.post("$path/participations") { auth(volunteer) }.status shouldBe HttpStatusCode.Created
            transaction {
                exec("""
                    WITH route AS (
                        INSERT INTO journeys(name,creator,association,total_distance,total_elevation_gain)
                        SELECT 'Crêtes',owner,association,33000,340 FROM events WHERE id_event=$event RETURNING id_journey
                    )
                    INSERT INTO event_journey_steps(event,journey,position,activity)
                    SELECT $event,id_journey,1,'gravel' FROM route
                """)
            }
            val base = client.get("$group/board") { auth(owner) }.body<RideBoard>()
            val step = base.steps.single().id
            val start = base.group.now
            val create = CoordinationChange(0, "branch", name = "Grenoble", kind = "summit", step = step,
                pace = "easy", depart = start, meeting = "Sommet", at = start + 120000, lead = owner.id, sweep = rider.id)
            edit(create, rider).status shouldBe HttpStatusCode.Forbidden
            val departure = edit(create).body<Coordination>()
            departure.branches.single().activity shouldBe "gravel"
            departure.branches.single().climb shouldBe 340
            departure.branches.single().meters shouldBe 33000
            edit(create).status shouldBe HttpStatusCode.Conflict
            val message = BoardChange("post", announcement = true, text = "Pour Grenoble", branch = 1)
            board(message, rider).status shouldBe HttpStatusCode.Forbidden
            board(message).body<RideBoard>().posts.single().branch shouldBe 1
            client.get("$group/board") { auth(rider) }.body<RideBoard>().posts.single().text shouldBe "Pour Grenoble"
            client.get("$group/board") { auth(volunteer) }.body<RideBoard>().posts.isEmpty() shouldBe true
            val unrelated = client.get("$group/coordination") { auth(volunteer) }.body<Coordination>()
            unrelated.briefing.contains("Pour Grenoble") shouldBe false
            edit(CoordinationChange(1, "meeting", meeting = "Déjeuner", at = start + 240000,
                volunteer = volunteer.id)).body<Coordination>().meal.single().people shouldBe 2
            val stop = board(BoardChange("startStop", text = "Pause", step = step)).body<RideBoard>().stops.single()
            val marked = edit(CoordinationChange(2, "mark", branch = 1, state = "here"), rider).body<Coordination>()
            marked.marks.single().member shouldBe rider.id
            val actual = client.get("$group/board") { auth(owner) }.body<RideBoard>().stops.single()
            actual.id shouldBe stop.id
            actual.marks.single().state shouldBe "here"
            val ready = CoordinationChange(3, "ready", branch = 1, state = "ready")
            val checked = edit(ready, rider).body<Coordination>()
            checked.branches.single().ready shouldBe "ready"
            board(BoardChange("post", announcement = true, text = "Nouveau départ")).status shouldBe HttpStatusCode.OK
            board(BoardChange("incident", kind = "flat", lat = 45.0, lon = 5.0), rider).status shouldBe HttpStatusCode.OK
            val team = client.get("$group/coordination") { auth(owner) }.body<Coordination>()
            team.briefing.contains("Nouveau départ") shouldBe true
            team.briefing.contains("Pour Grenoble") shouldBe false
            team.version shouldBe checked.version
            (team.updated > checked.updated) shouldBe true
            val meal = client.get("$group/coordination") { auth(volunteer) }.body<Coordination>()
            meal.mealOnly shouldBe true
            edit(CoordinationChange(4, "choose", branch = 1), volunteer).status shouldBe HttpStatusCode.Forbidden
            meal.branches.isEmpty() shouldBe true
            meal.marks.isEmpty() shouldBe true
            meal.briefing shouldBe ""
            meal.meal.single().activity shouldBe "gravel"
            val limited = client.get("$group/board") { auth(volunteer) }.body<RideBoard>()
            limited.group.members.single().id shouldBe volunteer.id
            limited.posts.isEmpty() shouldBe true
            limited.incidents.isEmpty() shouldBe true
            val fresh = board(BoardChange("mark", id = stop.id, target = owner.id, state = "here", version = 0))
            fresh.status shouldBe HttpStatusCode.OK
            edit(CoordinationChange(4, "go", branch = 1)).status shouldBe HttpStatusCode.Conflict
            client.get("$group/coordination") { auth(owner) }.body<Coordination>()
                .branches.single().ready shouldBe "review"
        }
    }
})
