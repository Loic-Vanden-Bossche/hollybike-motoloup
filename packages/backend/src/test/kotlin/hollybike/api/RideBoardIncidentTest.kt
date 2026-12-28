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

class RideBoardIncidentTest : FunSpec({
    val rider = RideMember(1, "Nina", false, "easy", "rider", null, "pending", null, null, null)
    val helper = rider.copy(id = 2)
    val other = rider.copy(id = 3, pace = "main")
    val owner = other.copy(organizer = true)
    val incident = RideIncident(7, rider.id, "flat", "", rider.pace, 10, 1, null, "open", 45.0, 5.0, 120L)

    test("a single optional location and bounded description") {
        val valid = BoardChange("incident", kind = "fuel")
        valid.incidentDetails() shouldBe ""
        valid.copy(text = "  panne ", lat = 0.0, lon = 0.0).incidentDetails() shouldBe "panne"
        for (invalid in listOf(
            valid.copy(kind = "wrong"), valid.copy(text = "a".repeat(301)), valid.copy(lat = 45.0),
            valid.copy(lon = 5.0), valid.copy(lat = 91.0, lon = 1.0), valid.copy(lat = 0.0, lon = -181.0),
        )) shouldThrow<IllegalArgumentException> { invalid.incidentDetails() }
    }

    test("assistance is limited to the pace and confirmed separately by the reporter") {
        val take = BoardChange("take", incident.id, 1)
        shouldThrow<GroupDenied> { incident.change(other, take) }
        shouldThrow<GroupDenied> { incident.change(rider, take) }
        val taken = incident.change(helper, take)
        taken.visibleTo(helper.copy(pace = "main")) shouldBe true
        taken.visibleTo(owner) shouldBe true
        taken.visibleTo(other) shouldBe false
        shouldThrow<GroupConflict> { taken.change(owner, take) }
        shouldThrow<GroupConflict> { taken.change(owner, take.copy(version = 2)) }
        val fix = BoardChange("fixed", incident.id, 2)
        shouldThrow<GroupDenied> { taken.change(owner, fix) }
        val fixed = taken.change(helper, fix)
        fixed.state shouldBe "fixed"
        val close = BoardChange("closeIncident", incident.id, 3)
        shouldThrow<GroupDenied> { fixed.change(helper, close) }
        fixed.change(helper, close.copy(action = "release")).state shouldBe "open"
        val done = fixed.change(rider, close)
        done.lat shouldBe null
        done.lon shouldBe null
        done shouldBe fixed.change(owner, close)
        shouldThrow<GroupConflict> { done.change(owner, close.copy(version = 4)) }
    }
})

class RideBoardIncidentApiTest : IntegrationSpec({
    test("an incident never replaces a newer signal or revives an expired position") {
        onPremiseTestApp { client ->
            val owner = UserStore.user1
            val rider = UserStore.user2
            val guest = UserStore.admin1
            val path = "/api/events/${EventStore.event2Asso1User1.id}"
            suspend fun edit(action: BoardChange, who: Pair<Int, String> = rider) = client.patch("$path/group/board") {
                auth(who)
                contentType(ContentType.Application.Json)
                setBody(action)
            }
            suspend fun signal(value: String) = client.patch("$path/group") {
                auth(rider)
                contentType(ContentType.Application.Json)
                setBody(GroupChange("signal", value = value))
            }
            client.post("$path/participations") { auth(guest) }.status shouldBe HttpStatusCode.Created
            client.patch("$path/group") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(GroupChange("assign", target = rider.id, duty = "rider", pace = "easy"))
            }.status shouldBe HttpStatusCode.OK
            signal("mechanical").status shouldBe HttpStatusCode.OK
            val report = BoardChange("incident", kind = "flat", lat = 45.0, lon = 5.0)
            val incident = edit(report).body<RideBoard>().incidents.single()
            incident.lat shouldBe 45.0
            incident.expires shouldBe incident.at + 7_200_000L
            edit(report).status shouldBe HttpStatusCode.Conflict
            client.get("$path/group/board") { auth(guest) }.body<RideBoard>().incidents.isEmpty() shouldBe true
            val take = BoardChange("take", incident.id, 1)
            edit(take, guest).status shouldBe HttpStatusCode.Conflict
            edit(take, owner).body<RideBoard>().incidents.single().helper shouldBe owner.id
            edit(take, owner).status shouldBe HttpStatusCode.Conflict
            edit(BoardChange("fixed", incident.id, 2), owner).body<RideBoard>().incidents.single().state shouldBe "fixed"
            signal("pause").status shouldBe HttpStatusCode.OK
            val done = edit(BoardChange("closeIncident", incident.id, 3)).body<RideBoard>()
            done.group.members.single { it.id == rider.id }.signal shouldBe "pause"
            done.incidents.single().lat shouldBe null
            signal("mechanical").status shouldBe HttpStatusCode.OK
            val second = edit(report).body<RideBoard>().incidents.first()
            transaction { exec("UPDATE ride_incidents SET expires_at=1 WHERE id=${second.id}") }
            client.get("$path/group/board") { auth(owner) }.body<RideBoard>().incidents.first().lat shouldBe null
            transaction {
                (connection.connection as Connection).clearExpiredIncidents()
                exec("SELECT count(*) FROM ride_incidents WHERE lat IS NOT NULL OR lon IS NOT NULL") {
                    it.next()
                    it.getInt(1)
                }
            } shouldBe 0
            val closed = edit(BoardChange("closeIncident", second.id, 1), owner).body<RideBoard>()
            closed.group.members.single { it.id == rider.id }.signal shouldBe null
        }
    }
})
