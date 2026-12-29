package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.access.*
import hollybike.api.services.waitlist.WaitChange
import hollybike.api.services.waitlist.WaitStatus
import hollybike.api.stores.EventStore
import hollybike.api.stores.UserStore
import hollybike.api.types.auth.TAuthInfo
import io.kotest.matchers.shouldBe
import io.ktor.client.*
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import kotlinx.coroutines.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction

private class DiscoveryRide(val client: HttpClient) {
    val event = EventStore.event6Asso1User2.id
    val owner = UserStore.user2
    val member = UserStore.user1
    val admin = UserStore.admin1
    val outsider = UserStore.user3
    val path = "/api/events/$event"

    suspend inline fun <reified T> post(url: String, data: T, who: Pair<Int, String>? = null) = client.post(url) {
        if (who != null) auth(who)
        contentType(ContentType.Application.Json)
        setBody(data)
    }

    suspend fun manage(change: AccessChange, who: Pair<Int, String> = owner) = post("$path/access", change, who)
    suspend fun board() = client.get("$path/access") { auth(owner) }.body<AccessBoard>()
    suspend fun open() = manage(AccessChange("open", rules = "Casque et gants")).body<AccessBoard>().link!!
    suspend fun guest(change: DiscoveryChange) = post("/api/discovery", change)
    suspend fun request(link: String, email: String = "alice@example.test") =
        guest(DiscoveryChange("request", link, "Alice", email)).body<Guest>()
    suspend fun join(who: Pair<Int, String>) = client.post("$path/participations") { auth(who) }
    suspend fun capacity(people: Int) = post("$path/waitlist",
        WaitChange("limits", people, people, minutes = 60, version = 0), owner).body<WaitStatus>()
    suspend fun waitlist() = client.get("$path/waitlist") { auth(owner) }.body<WaitStatus>()
    suspend fun meetings(who: Pair<Int, String>) = client.get("/api/meetings") { auth(who) }.body<List<Meeting>>()
    suspend fun link(pass: String, who: Pair<Int, String>) = post("/api/discovery/link", PassLink(pass), who)

    fun finish() = transaction {
        exec("""
            UPDATE events SET start_date_time=now()-interval '2 hours',end_date_time=now()-interval '1 hour'
            WHERE id_event=$event
        """)
    }
}

class DiscoveryTest : IntegrationSpec({
    test("public preview, pass approval and revocation never create a member, and offer the released seat once") {
        onPremiseTestApp { client -> with(DiscoveryRide(client)) {
            capacity(2)
            manage(AccessChange("open", rules = "Club"), member).status shouldBe HttpStatusCode.Forbidden
            val invalid = open()
            val link = open()
            guest(DiscoveryChange("preview", invalid)).status shouldBe HttpStatusCode.Gone
            val preview = guest(DiscoveryChange("preview", link)).body<Guest>()
            preview.program shouldBe null
            preview.pass shouldBe null
            val pending = request(link)
            pending.program shouldBe null
            guest(DiscoveryChange("request", link, "Alice", "Alice@Example.test")).status shouldBe HttpStatusCode.Conflict
            val pass = pending.pass!!
            val status = DiscoveryChange("status", pass = pass)
            guest(status).body<Guest>().pass shouldBe null
            client.get("$path/access") { bearerAuth(pass) }.status shouldBe HttpStatusCode.Unauthorized
            val id = board().requests.single().id
            manage(AccessChange("accept", request = id), outsider).status shouldBe HttpStatusCode.Forbidden
            manage(AccessChange("accept", request = id)).body<AccessBoard>().remaining shouldBe 0
            guest(status).body<Guest>().program.isNullOrBlank() shouldBe false
            join(member).status shouldBe HttpStatusCode.Conflict
            post("$path/waitlist", WaitChange("queue"), member).body<WaitStatus>().mine!!.position shouldBe 1
            val revoke = AccessChange("revoke", request = id)
            manage(revoke).body<AccessBoard>().remaining shouldBe 0
            manage(revoke).status shouldBe HttpStatusCode.Conflict
            guest(status).status shouldBe HttpStatusCode.Gone
            guest(DiscoveryChange("feedback", pass = pass, feedback = "Privé")).status shouldBe HttpStatusCode.Gone
            waitlist().apply {
                registered shouldBe 1
                held shouldBe 1
                queue.size shouldBe 1
            }
            board().metrics shouldBe Metrics(1, 0, 0)
        } }
    }

    test("guest approval competes with direct clients for the last available place, never auto-queues") {
        onPremiseTestApp { client -> with(DiscoveryRide(client)) {
            capacity(2)
            request(open())
            val accept = AccessChange("accept", request = board().requests.single().id)
            val attempts = coroutineScope {
                listOf(
                    async(Dispatchers.IO) { manage(accept).status },
                    async(Dispatchers.IO) { join(member).status },
                    async(Dispatchers.IO) { join(admin).status },
                ).awaitAll()
            }
            attempts.count { it.isSuccess() } shouldBe 1
            attempts.count { it == HttpStatusCode.Conflict } shouldBe 2
            waitlist().apply {
                registered shouldBe 2
                held shouldBe 0
                waiting shouldBe 0
            }
        } }
    }

    test("an invitation to another club reserves the route, isolates directories and protects confirmed bookings") {
        onPremiseTestApp { client -> with(DiscoveryRide(client)) {
            capacity(3)
            transaction {
                exec("""
                    WITH route AS (
                        INSERT INTO journeys(name,creator,association) SELECT 'Lac',owner,association
                        FROM events WHERE id_event=$event RETURNING id_journey
                    )
                    INSERT INTO event_journey_steps(event,journey,position) SELECT $event,id_journey,1 FROM route
                """)
            }
            val step = board().steps.single().id
            val invite = AccessChange("invite", club = 3, step = step, referent = "Camille", places = 2)
            val q = manage(invite).body<AccessBoard>().quotas.single()
            waitlist().held shouldBe 2
            join(member).status shouldBe HttpStatusCode.Conflict
            val first = meetings(outsider).single()
            first.quotas.single().route shouldBe "Lac"
            meetings(owner).isEmpty() shouldBe true
            val book = AccessChange("join", quota = q.id)
            post("/api/meetings", book, owner).status shouldBe HttpStatusCode.Forbidden
            post("/api/meetings", book, outsider).body<List<Meeting>>().single().quotas.single().joined shouldBe true
            post("/api/meetings", book, outsider).status shouldBe HttpStatusCode.Conflict
            post("/api/meetings", book, UserStore.user4).status shouldBe HttpStatusCode.OK
            post("/api/meetings", book, UserStore.admin2).status shouldBe HttpStatusCode.Conflict
            client.get("$path/access") { auth(outsider) }.status shouldBe HttpStatusCode.Forbidden
            client.get("$path/waitlist") { auth(outsider) }.status shouldBe HttpStatusCode.Forbidden
            client.get("$path/group") { auth(outsider) }.status shouldBe HttpStatusCode.Forbidden
            client.get("/api/users/${outsider.id}") { auth(admin) }.status.isSuccess() shouldBe false
            client.get("/api/users/${member.id}") { auth(UserStore.admin2) }.status.isSuccess() shouldBe false
            manage(invite.copy(places = 1)).status shouldBe HttpStatusCode.Conflict
            manage(AccessChange("cancelQuota", quota = q.id)).status shouldBe HttpStatusCode.Conflict
            waitlist().registered shouldBe 3
            post("/api/meetings", book.copy(action = "leave"), outsider).status shouldBe HttpStatusCode.OK
            manage(invite.copy(places = 1)).body<AccessBoard>().remaining shouldBe 1
            join(member).status shouldBe HttpStatusCode.Created
        } }
    }

    test("withdrawal, expiry and cancellation erase further access, including on republication") {
        onPremiseTestApp { client -> with(DiscoveryRide(client)) {
            capacity(2)
            val link = open()
            val pass = request(link).pass!!
            val status = DiscoveryChange("status", pass = pass)
            manage(AccessChange("accept", request = board().requests.single().id)).status shouldBe HttpStatusCode.OK
            guest(status.copy(action = "withdraw")).status shouldBe HttpStatusCode.NoContent
            guest(status).status shouldBe HttpStatusCode.Gone
            board().remaining shouldBe 1
            val replacement = request(link).pass!!
            val accepted = board().requests.first()
            manage(AccessChange("accept", request = accepted.id)).status shouldBe HttpStatusCode.OK
            transaction {
                val sql = connection.connection as java.sql.Connection
                exec("UPDATE events SET status=3 WHERE id_event=$event")
                hollybike.api.services.waitlist.Registration.close(sql, event)
                exec("UPDATE events SET status=2 WHERE id_event=$event")
            }
            guest(status.copy(pass = replacement)).status shouldBe HttpStatusCode.Gone
            guest(DiscoveryChange("preview", link)).status shouldBe HttpStatusCode.Gone
            board().remaining shouldBe 1
            val expiring = request(open()).pass!!
            manage(AccessChange("accept", request = board().requests.first().id)).status shouldBe HttpStatusCode.OK
            transaction {
                exec("UPDATE events SET start_date_time=now()-interval '32 days',end_date_time=now()-interval '31 days' WHERE id_event=$event")
            }
            guest(status.copy(pass = expiring)).status shouldBe HttpStatusCode.Gone
        } }
    }

    test("the return count only includes attendance at a later ride in the same club") {
        onPremiseTestApp { client -> with(DiscoveryRide(client)) {
            val link = open()
            guest(DiscoveryChange("preview", link)).status shouldBe HttpStatusCode.OK
            request(link)
            val id = board().requests.single().id
            manage(AccessChange("accept", request = id)).status shouldBe HttpStatusCode.OK
            finish()
            manage(AccessChange("attend", request = id)).status shouldBe HttpStatusCode.OK
            board().metrics shouldBe Metrics(1, 1, 0)
            transaction {
                exec("INSERT INTO discovery_links (event,rules) SELECT id_event,'Essai' FROM events WHERE id_event IN (1,7)")
                exec("""
                    INSERT INTO discovery_passes(event,name,email,rules,state,attended)
                    SELECT e.id_event,'Alice','alice@example.test','Essai','accepted',e.id_event=7
                    FROM events e WHERE e.id_event IN (1,7)
                """)
            }
            board().metrics shouldBe Metrics(1, 1, 0)
            transaction { exec("UPDATE discovery_passes SET attended=true WHERE event=1") }
            board().metrics shouldBe Metrics(1, 1, 1)
        } }
    }

    test("existing account must prove it owns the email after the organizer checks attendance and office approves") {
        onPremiseTestApp { client -> with(DiscoveryRide(client)) {
            val pass = request(open(), member.value).pass!!
            val id = board().requests.single().id
            manage(AccessChange("accept", request = id)).status shouldBe HttpStatusCode.OK
            join(member).status shouldBe HttpStatusCode.Conflict
            link(pass, member).status shouldBe HttpStatusCode.Forbidden
            val membership = DiscoveryChange("membership", pass = pass)
            guest(membership).status shouldBe HttpStatusCode.Conflict
            finish()
            guest(membership).status shouldBe HttpStatusCode.Conflict
            manage(AccessChange("attend", request = id)).status shouldBe HttpStatusCode.OK
            guest(DiscoveryChange("feedback", pass = pass, feedback = "Merci")).body<Guest>().apply {
                program shouldBe null
                feedback shouldBe "Merci"
                contact shouldBe false
            }
            guest(membership).body<Guest>().membership shouldBe "requested"
            val approve = AccessChange("approveMembership", request = id)
            manage(approve).status shouldBe HttpStatusCode.Forbidden
            manage(approve, admin).status shouldBe HttpStatusCode.OK
            post("/api/discovery/signup", PassSignup(pass, "Alice", "Fictionnel46")).status shouldBe HttpStatusCode.Conflict
            link(pass, outsider).status shouldBe HttpStatusCode.Forbidden
            link(pass, owner).status shouldBe HttpStatusCode.Forbidden
            link(pass, member).status shouldBe HttpStatusCode.NoContent
            guest(membership).status shouldBe HttpStatusCode.Gone
            link(pass, member).status shouldBe HttpStatusCode.Gone
            board().metrics.first shouldBe 1
            waitlist().registered shouldBe 2
        } }
    }

    test("new membership produces a member session only once and keeps a single entry in the history") {
        onPremiseTestApp { client -> with(DiscoveryRide(client)) {
            val pass = request(open()).pass!!
            val signup = PassSignup(pass, "Alice", "Fictionnel46")
            post("/api/discovery/signup", signup).status shouldBe HttpStatusCode.Forbidden
            val id = board().requests.single().id
            manage(AccessChange("accept", request = id)).status shouldBe HttpStatusCode.OK
            finish()
            manage(AccessChange("attend", request = id)).status shouldBe HttpStatusCode.OK
            guest(DiscoveryChange("membership", pass = pass)).status shouldBe HttpStatusCode.OK
            manage(AccessChange("approveMembership", request = id), admin).status shouldBe HttpStatusCode.OK
            post("/api/discovery/signup", signup.copy(password = "abc")).status shouldBe HttpStatusCode.BadRequest
            val session = post("/api/discovery/signup", signup).body<TAuthInfo>()
            post("/api/discovery/signup", signup).status shouldBe HttpStatusCode.Gone
            client.get("$path/access") { bearerAuth(session.token) }.status shouldBe HttpStatusCode.Forbidden
            client.get("$path/waitlist") { bearerAuth(session.token) }.body<WaitStatus>().joined shouldBe true
            board().requests.single().state shouldBe "linked"
            waitlist().registered shouldBe 2
        } }
    }
})
