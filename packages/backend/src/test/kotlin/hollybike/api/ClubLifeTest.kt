package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.club.*
import hollybike.api.services.notifications.InboxPage
import hollybike.api.services.polls.*
import hollybike.api.services.waitlist.WaitStatus
import hollybike.api.stores.UserStore
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.client.statement.*
import io.ktor.http.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection

class ClubLifeTest : IntegrationSpec({
    val owner = UserStore.user1
    val rider = UserStore.user2
    val admin = UserStore.admin1
    val outside = UserStore.user3

    test("poll opt-in survives closing but not explicit opt-out, publication uses final schedule") {
        onPremiseTestApp { client ->
            val start = System.currentTimeMillis() + 86400000L
            val question = PollQuestion("Vallée", listOf(PollSlot(start, start + 3600000)),
                listOf(PollRide("La passerelle", "easy", 1000)))
            val poll = client.post("/api/ride-polls") {
                auth(owner); contentType(ContentType.Application.Json); setBody(question)
            }.body<PollView>()
            val url = "/api/ride-polls/${poll.id}"
            suspend fun change(user: Pair<Int, String>, action: PollChange) = client.post(url) {
                auth(user); contentType(ContentType.Application.Json); setBody(action)
            }.body<PollView>()
            val vote = PollChange("vote", PollAnswer(listOf(0), 123456), notify = true)
            change(admin, vote).notify shouldBe true
            val revision = change(rider, vote).revision
            val id = change(owner, PollChange("draft", selected = 0, revision = revision)).event!!
            change(admin, PollChange("unsubscribe")).notify shouldBe false
            transaction {
                exec("UPDATE events SET start_date_time=start_date_time+interval '2 days',end_date_time=end_date_time+interval '2 days' WHERE id_event=$id")
            }
            client.patch("/api/events/$id/schedule") { auth(owner) }.status shouldBe HttpStatusCode.OK
            suspend fun notices(user: Pair<Int, String>) = client.get("/api/notifications/inbox") { auth(user) }
                .body<InboxPage>().items.map { it.notice }.filter { it.screen == "registration" }
            notices(admin).size shouldBe 0
            val notice = notices(rider).single()
            notice.event shouldBe id
            notice.departure shouldBe start + 2 * 86400000L
            notice.body.contains("123456") shouldBe false
            client.get("/api/events/$id/waitlist") { auth(rider) }.body<WaitStatus>().joined shouldBe false
        }
    }

    test("filter is private, unknown effort is explained and alerts require a free seat and a complete match") {
        onPremiseTestApp { client ->
            val path = "/api/club/selection"
            suspend fun select(change: SelectChange) = client.post(path) {
                auth(owner); contentType(ContentType.Application.Json); setBody(change)
            }.body<Selection>()
            client.get(path) { auth(owner) }.status shouldBe HttpStatusCode.OK
            transaction { exec("UPDATE events SET activity='gravel', people_limit=1 WHERE id_event=6") }
            val filter = RideFilter(activities = listOf("gravel"), effort = "moderate")
            val result = select(SelectChange("save", filter))
            result.subscribed shouldBe true
            result.rides.single().unknown shouldBe listOf("Effort inconnu")
            result.rides.single().available shouldBe false
            client.get(path) { auth(rider) }.body<Selection>().filter shouldBe RideFilter()
            select(SelectChange("preview", RideFilter(activities = listOf("mtb")))).relax shouldBe "activities"
            fun scan() = transaction { (connection.connection as Connection).selectionAlerts() }
            suspend fun count() = client.get("/api/notifications/inbox") { auth(owner) }.body<InboxPage>().items.size
            scan()
            transaction { exec("UPDATE events SET people_limit=2 WHERE id_event=6") }
            scan()
            count() shouldBe 0
            select(SelectChange("save", filter.copy(effort = null)))
            repeat(2) { scan() }
            count() shouldBe 1
            select(SelectChange("remove")).subscribed shouldBe false
        }
    }

    test("stable calendar UID and revision survive reschedule and cancellation, owner can revoke") {
        onPremiseTestApp { client ->
            val path = "/api/club/calendar"
            suspend fun edit(change: CalendarChange, who: Pair<Int,String> = owner) = client.post(path) {
                auth(who); contentType(ContentType.Application.Json); setBody(change)
            }
            val calendar = edit(CalendarChange("create")).body<PersonalCalendar>()
            val feed = calendar.path!!
            val sub = calendar.subscriptions.single().id
            val uid = "UID:ride-$sub-2@hollybike"
            fun String.item() = substringAfter(uid).substringBefore("END:VEVENT")
            val first = client.get(feed).bodyAsText()
            first.contains(uid) shouldBe true
            first.item().contains("SEQUENCE:0") shouldBe true
            client.get(feed).bodyAsText() shouldBe first
            transaction { exec("UPDATE events SET start_date_time=start_date_time+interval '1 hour' WHERE id_event=2") }
            client.get(feed).bodyAsText().item().contains("SEQUENCE:1") shouldBe true
            transaction { exec("UPDATE events SET status=3 WHERE id_event=2") }
            client.get(feed).bodyAsText().item().contains("STATUS:CANCELLED") shouldBe true
            val revoke = CalendarChange("revoke", sub)
            edit(revoke, rider).status shouldBe HttpStatusCode.Forbidden
            edit(revoke).status shouldBe HttpStatusCode.OK
            client.get(feed).status shouldBe HttpStatusCode.NotFound
            icalText("SUMMARY:" + "é".repeat(90) + "\r\nBEGIN:VEVENT").split("\r\n").all {
                it.encodeToByteArray().size <= 75 && !it.startsWith("BEGIN:")
            } shouldBe true
        }
    }

    test("membership renewal checks season, club and opt out before sending") {
        onPremiseTestApp { client ->
            val path = "/api/club/season?year=2027"
            suspend fun edit(change: SeasonChange, who: Pair<Int, String> = admin) = client.post(path) {
                auth(who); contentType(ContentType.Application.Json); setBody(change)
            }
            val save = SeasonChange("save", owner.id, System.currentTimeMillis() + 100000L)
            edit(save, owner).status shouldBe HttpStatusCode.Forbidden
            edit(save.copy(member = outside.id)).status shouldBe HttpStatusCode.Forbidden
            edit(save).status shouldBe HttpStatusCode.OK
            val own = client.get(path) { auth(owner) }.body<Season>()
            own.members.single().until shouldBe save.until
            own.members.single().renew shouldBe true
            client.get("/api/club/season?year=2028") { auth(owner) }.body<Season>().members.single().until shouldBe null
            val remind = SeasonChange("remind", members = listOf(owner.id), message = "Pensez à renouveler")
            edit(SeasonChange("preference", enabled = false), owner).status shouldBe HttpStatusCode.OK
            edit(remind).status shouldBe HttpStatusCode.Conflict
            edit(SeasonChange("preference", enabled = true), owner).status shouldBe HttpStatusCode.OK
            repeat(2) { edit(remind).status shouldBe HttpStatusCode.OK }
            client.get("/api/notifications/inbox") { auth(owner) }.body<InboxPage>().items.size shouldBe 1
        }
    }

    test("matching protects conversations and seat capacity until both people agree") {
        onPremiseTestApp { client ->
            val path = "/api/events/6/saddles"
            suspend fun edit(who: Pair<Int,String>, change: MatchChange) = client.post(path) {
                auth(who); contentType(ContentType.Application.Json); setBody(change)
            }
            client.get(path) { auth(outside) }.status shouldBe HttpStatusCode.Forbidden
            val offer = MatchChange("offer", sector = "Annecy", outbound = 510, back = 1040)
            edit(rider, offer.copy(sector = "3 rue des Vignes")).status shouldBe HttpStatusCode.BadRequest
            edit(rider, offer).status shouldBe HttpStatusCode.OK
            val search = offer.copy(action = "search")
            edit(owner, search.copy(back = null)).body<Saddles>().matches.size shouldBe 0
            edit(owner, search).body<Saddles>().matches.single().member shouldBe rider.id
            val pair = edit(owner, MatchChange("request", rider.id)).body<Saddles>().pairId!!
            edit(owner, MatchChange("accept", pairId = pair)).status shouldBe HttpStatusCode.Forbidden
            edit(owner, MatchChange("message", pairId = pair, text = "À la gare")).status shouldBe HttpStatusCode.OK
            client.get(path) { auth(admin) }.body<Saddles>().pair shouldBe null
            val approved = edit(rider, MatchChange("accept", pairId = pair)).body<Saddles>().pair!!
            approved.messages.single().text shouldBe "À la gare"
            val confirm = MatchChange("confirm", pairId = pair)
            transaction { exec("UPDATE events SET people_limit=1 WHERE id_event=6") }
            edit(owner, confirm).status shouldBe HttpStatusCode.Conflict
            transaction { exec("UPDATE events SET people_limit=2,bike_limit=1 WHERE id_event=6") }
            edit(owner, confirm).body<Saddles>().pair!!.state shouldBe "confirmed"
            val status = client.get("/api/events/6/waitlist") { auth(owner) }.body<WaitStatus>()
            status.registered shouldBe 2
            status.motorcycles shouldBe 1
            transaction { exec("UPDATE events SET activity='mtb' WHERE id_event=6") }
            client.get(path) { auth(owner) }.status shouldBe HttpStatusCode.Forbidden
        }
    }

    test("welcome contact is private, relay deletes messages, stale reply cannot cross to another pair") {
        onPremiseTestApp { client ->
            val path = "/api/events/2/welcome"
            suspend fun edit(who: Pair<Int,String>, change: MatchChange) = client.post(path) {
                auth(who); contentType(ContentType.Application.Json); setBody(change)
            }
            client.post("/api/events/2/participations") { auth(admin) }.status shouldBe HttpStatusCode.Created
            val start = client.get("/api/events/2/waitlist") { auth(owner) }.body<WaitStatus>().start
            edit(admin, MatchChange("request")).body<Welcome>().requested shouldBe true
            val volunteer = MatchChange("volunteer", place = "Parvis du club", time = start - 600000L)
            edit(owner, volunteer).body<Welcome>().waiting.single().member shouldBe admin.id
            val paired = edit(owner, MatchChange("accept", admin.id)).body<Welcome>()
            val message = MatchChange("message", pairId = paired.pairId, text = "Mon vélo est bleu")
            edit(admin, message).body<Welcome>().place shouldBe volunteer.place
            client.get(path) { auth(rider) }.body<Welcome>().messages.isEmpty() shouldBe true
            edit(owner, MatchChange("relay", pairId = paired.pairId)).status shouldBe HttpStatusCode.OK
            edit(rider, volunteer).body<Welcome>().waiting.single().member shouldBe admin.id
            edit(rider, MatchChange("accept", admin.id)).body<Welcome>().messages.isEmpty() shouldBe true
            edit(admin, message).status shouldBe HttpStatusCode.Conflict
        }
    }

    test("rally validates once in order, never leaks other codes or a different shift") {
        onPremiseTestApp { client ->
            val path = "/api/events/2/rally"
            suspend fun edit(change: RallyChange, who: Pair<Int,String> = owner) = client.post(path) {
                auth(who); contentType(ContentType.Application.Json); setBody(change)
            }
            val step = RallyChange("add", name = "Lac", clue = "Trouve le canard")
            edit(step, rider).status shouldBe HttpStatusCode.Forbidden
            edit(step).status shouldBe HttpStatusCode.OK
            val steps = edit(step.copy(name = "Col")).body<Rally>().steps
            val view = edit(RallyChange("team", team = "Les Roues"), rider).body<Rally>()
            view.steps.last().clue shouldBe null
            view.steps.all { it.code == null } shouldBe true
            val check = RallyChange("check", steps.first().id, code = steps.first().code!!)
            edit(check.copy(team = "Ancienne équipe"), rider).status shouldBe HttpStatusCode.Conflict
            edit(check.copy(id = steps.last().id, code = steps.last().code!!), rider).status shouldBe HttpStatusCode.Conflict
            repeat(2) { edit(check, rider).body<Rally>().points shouldBe 1 }
            val thanks = RallyChange("help", steps.first().id, team = "Les Roues")
            edit(thanks, rider).status shouldBe HttpStatusCode.Forbidden
            repeat(2) { edit(thanks).status shouldBe HttpStatusCode.OK }
            client.get(path) { auth(rider) }.body<Rally>().points shouldBe 2
            edit(RallyChange("remove", steps.first().id)).status shouldBe HttpStatusCode.Conflict
        }
    }
})
