package hollybike.api

import hollybike.api.base.*
import hollybike.api.repository.User
import hollybike.api.services.NotificationService
import hollybike.api.services.notifications.*
import hollybike.api.types.notification.TNotificationDeviceTokenUpsert
import org.slf4j.LoggerFactory
import hollybike.api.stores.UserStore
import hollybike.api.types.websocket.AddedToEventNotification
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import java.time.Instant

class NotificationCenterTest : IntegrationSpec({
    val path = "/api/notifications/inbox"
    fun insert() = transaction {
        (connection.connection as Connection).insertNotice(2, AddedToEventNotification(2, "Les Bauges"))!!
    }

    test("private even for root, stable cursor, account-bound tap and snapshot read") {
        onPremiseTestApp { client ->
            client.get(path).status shouldBe HttpStatusCode.Unauthorized
            suspend fun change(body: InboxChange, who: Pair<Int,String> = UserStore.user1) = client.post(path) {
                auth(who)
                contentType(ContentType.Application.Json)
                setBody(body)
            }
            suspend fun page(query: String = "") = client.get(path + query) { auth(UserStore.user1) }.body<InboxPage>()
            repeat(31) { insert() }
            val first = page()
            first.unread shouldBe 31
            first.items.size shouldBe 30
            first.push shouldBe false
            client.get(path) { auth(UserStore.root) }.body<InboxPage>().items.size shouldBe 0
            change(InboxChange("read", first.through), UserStore.root).status shouldBe HttpStatusCode.NotFound
            val last = insert()
            page("?before=${first.next}").items.size shouldBe 1
            change(InboxChange("all", through = first.through)).status shouldBe HttpStatusCode.OK
            page("?unread=true").items.single().id shouldBe last
            change(InboxChange("open", last, receipt = "wrong")).status shouldBe HttpStatusCode.NotFound
            page("?summary=true").unread shouldBe 1
            val receipt = transaction { exec("SELECT receipt FROM notifications WHERE id_notification=$last") {
                it.next(); it.getString(1)
            }!! }
            change(InboxChange("verify", last, receipt = "wrong")).status shouldBe HttpStatusCode.NotFound
            change(InboxChange("verify", last, receipt = receipt)).body<InboxResult>().event shouldBe 2
            page().unread shouldBe 1
            change(InboxChange("open", last, receipt = receipt)).body<InboxResult>().event shouldBe 2
            page().unread shouldBe 0
            change(InboxChange("unread", last)).status shouldBe HttpStatusCode.OK
            page().unread shouldBe 1
            change(InboxChange("settings", settings = AlertSettings(zone = "invalid"))).status shouldBe HttpStatusCode.BadRequest
            val prefs = AlertSettings(muted = setOf("registration"), discreet = true)
            change(InboxChange("settings", settings = prefs)).status shouldBe HttpStatusCode.OK
            page().settings shouldBe prefs
        }
    }

    test("active offers survive read filters but not refusal or an account change") {
        onPremiseTestApp { client ->
            suspend fun offers(who: Pair<Int, String> = UserStore.user1) = client.get("$path?offers=true&unread=true") {
                auth(who)
            }.body<InboxPage>().offers
            offers() shouldBe emptyList<PendingOffer>()
            val deadline = Instant.now().plusSeconds(1200).toEpochMilli()
            transaction {
                exec("UPDATE events SET status=2, start_date_time=now()+interval '2 hours' WHERE id_event=1")
                exec("INSERT INTO event_waitlist(event,member,deadline) VALUES (1,2,$deadline)")
            }
            offers()!!.single().due shouldBe deadline
            offers(UserStore.root) shouldBe emptyList<PendingOffer>()
            transaction { exec("DELETE FROM event_waitlist WHERE event=1 AND member=2") }
            offers() shouldBe emptyList<PendingOffer>()
        }
    }

    test("switching accounts retires queued alerts on a shared phone; a late failure cannot retire a rotated token") {
        onPremiseTestApp { client ->
            client.get(path) { auth(UserStore.user1) }.status shouldBe HttpStatusCode.OK
            val db = transaction { db }
            val service = NotificationService(db, LoggerFactory.getLogger(NotificationService::class.java), false, null)
            val a = transaction {
                exec("""INSERT INTO tokens("user",device,token) VALUES (2,'one','first'),(3,'two','second')""")
                User[2]
            }
            val b = transaction { User[3] }
            val phone = TNotificationDeviceTokenUpsert("one", "android", "shared")
            fun presentation() = transaction {
                exec("SELECT presentation_id FROM notification_device_tokens WHERE active AND device_id='one'") {
                    check(it.next())
                    it.getString(1)
                }
            }
            val optIn = phone.copy(presentationId = "0123456789abcdef".repeat(2))
            for (invalid in listOf("", "a".repeat(31), "G".repeat(32), "a".repeat(33))) {
                shouldThrow<IllegalArgumentException> { service.bindDevice(a, phone.copy(presentationId = invalid)) }
            }
            shouldThrow<IllegalArgumentException> { service.bindDevice(a, optIn.copy(platform = "other")) }
            service.bindDevice(a, optIn)
            presentation() shouldBe optIn.presentationId
            service.bindDevice(a, phone)
            presentation() shouldBe null
            val worker = service.delivery
            insert()
            service.bindDevice(b, phone.copy(deviceId = "two"))
            worker.deliver { _,_,_ -> error("wrong account") } shouldBe true
            val ride = AddedToEventNotification(2, "Les Bauges")
            service.send(b, ride)
            var calls = 0
            worker.deliver { _,_,_ ->
                calls++
                service.bindDevice(b, phone.copy(deviceId = "two", token = "new"))
                PushSendResult.InvalidToken
            } shouldBe true
            service.send(b, ride)
            worker.deliver { token,_,_ ->
                calls++
                token shouldBe "new"
                PushSendResult.Success
            } shouldBe true
            calls shouldBe 2
            transaction { exec("DELETE FROM tokens WHERE device='two'") }
            service.send(b, ride)
            worker.deliver { _,_,_ -> error("signed out") } shouldBe true
        }
    }

    test("weather scan ignores a cancelled ride, respects late changes and deduplicates by departure") {
        onPremiseTestApp { client ->
            client.get(path) { auth(UserStore.user1) }.status shouldBe HttpStatusCode.OK
            val now = Instant.parse("2026-03-20T08:00:00Z")
            val db = transaction {
                exec("""UPDATE events SET status=2, start_date_time='2026-03-20 10:00:00',
                    end_date_time='2026-03-20 14:00:00' WHERE id_event=1""")
                exec("""WITH waypoint AS (
                    INSERT INTO positions (latitude,longitude,place_type) VALUES (45.5731,5.9217,'city') RETURNING id_position
                ), ride AS (
                    INSERT INTO journeys (association,creator,name,start,"end")
                    SELECT e.association,e.owner,'Boucle test',id_position,id_position
                    FROM waypoint, events e WHERE e.id_event=1 RETURNING id_journey
                ) INSERT INTO event_journey_steps (event,journey,position) SELECT 1,id_journey,1 FROM ride""")
                db
            }
            val inbox = Inbox(db, true, true)
            var requests = 0
            val watch = WeatherWatch(db, fetch = { points ->
                requests++
                points.size shouldBe 1
                if (requests == 1) transaction { exec("UPDATE events SET status=3 WHERE id_event=1") }
                RideForecast.decode(points, """{"hourly":{
                    "time":[${now.epochSecond+7200},${now.epochSecond+21600}],"weather_code":[95,0]
                }}""")
            }, clock = { now })
            repeat(2) { watch.scan() }
            requests shouldBe 1
            inbox.page(2, null, false, false).items shouldBe emptyList<InboxItem>()
            transaction { exec("UPDATE events SET status=2 WHERE id_event=1") }
            repeat(2) { watch.scan() }
            requests shouldBe 2
            val page = inbox.page(2, null, false, false)
            page.weatherAlerts shouldBe true
            page.items.single().notice.body shouldBe "Départ · orage. Prévisions Open-Meteo."
            inbox.page(3, null, false, false).unread shouldBe 0
            transaction { exec("UPDATE events SET start_date_time='2026-03-20 10:30:00' WHERE id_event=1") }
            watch.scan()
            inbox.page(2, null, false, false).items.size shouldBe 2
        }
    }

    test("Europe/Paris quiet hours straddle midnight and adjust for summer time") {
        val prefs = AlertSettings(quiet = true)
        prefs.allows("club", Instant.parse("2026-07-14T20:00:00Z")) shouldBe false
        prefs.allows("club", Instant.parse("2026-07-15T05:59:59Z")) shouldBe false
        prefs.allows("club", Instant.parse("2026-07-15T06:00:00Z")) shouldBe true
        prefs.allows("club", Instant.parse("2026-12-19T20:00:00Z")) shouldBe true
    }

    test("one reminder per ride and time, re-check cancellations, mute, retry and retire invalid devices") {
        onPremiseTestApp { client ->
            client.get(path) { auth(UserStore.user1) }.status shouldBe HttpStatusCode.OK
            val db = transaction { db }
            val worker = Delivery(db)
            val inbox = Inbox(db, true)
            transaction {
                exec("""INSERT INTO tokens("user",device,token) VALUES (2,'demo','fake')""")
                exec("""INSERT INTO notification_device_tokens("user",device_id,platform,token) VALUES (2,'demo','android','test')""")
                exec("UPDATE events SET status=2, start_date_time=now()+interval '59 minutes' WHERE id_event=1")
            }
            repeat(2) { worker.reminders() }
            inbox.page(2, null, false, false).items.single().notice.category shouldBe "hour"
            transaction { exec("UPDATE events SET status=3 WHERE id_event=1") }
            worker.deliver { _,_,_ -> error("cancelled") } shouldBe true
            worker.deliver { _,_,_ -> error("duplicate") } shouldBe false
            val muted = AlertSettings(muted = setOf("registration"))
            inbox.change(2, InboxChange("settings", settings = muted))
            insert()
            worker.deliver { _,_,_ -> error("muted") } shouldBe true
            inbox.change(2, InboxChange("settings", settings = AlertSettings(discreet = true)))
            val id = insert()
            val now = Instant.now()
            var calls = 0
            worker.deliver(now) { _,_,payload ->
                calls++
                payload.title shouldBe "HollyBike"
                payload.eventId shouldBe null
                PushSendResult.Failure
            } shouldBe true
            worker.deliver(now) { _,_,_ -> error("too soon") } shouldBe false
            worker.deliver(now.plusSeconds(31)) { _,n,_ ->
                calls++
                n shouldBe id
                PushSendResult.Success
            } shouldBe true
            calls shouldBe 2
            inbox.change(2, InboxChange("read", insert()))
            worker.deliver { _,_,_ -> error("seen") } shouldBe true
            insert()
            worker.deliver { _,_,_ -> PushSendResult.InvalidToken } shouldBe true
            insert()
            worker.deliver { _,_,_ -> error("invalid") } shouldBe false
        }
    }
})
