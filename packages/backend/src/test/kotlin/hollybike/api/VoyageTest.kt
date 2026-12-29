package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.group.rideSession
import hollybike.api.services.travel.DocumentChange
import hollybike.api.services.travel.DocumentStore
import hollybike.api.services.trip.*
import hollybike.api.services.workshop.WorkshopChange
import hollybike.api.services.workshop.WorkshopRoom
import hollybike.api.services.workshop.note
import hollybike.api.services.workshop.notes
import hollybike.api.services.voyage.*
import hollybike.api.stores.EventStore
import hollybike.api.stores.UserStore
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.time.LocalDate
import java.time.ZoneOffset

private const val hour = 3600000L

private class Weekend {
    val event = EventStore.event2Asso1User1.id
    val owner = UserStore.user1.id
    val rider = UserStore.user2.id
    val store = VoyageStore(transaction { db })
    val trip = TripStore(transaction { db })
    val first = LocalDate.now(ZoneOffset.UTC).plusDays(2)
    val start = first.atTime(8, 0).toInstant(ZoneOffset.UTC).toEpochMilli()
    val days = (0..1).map { i ->
        val whenDay = start + i * 24 * hour
        TripDay(first.plusDays(i.toLong()).toString(), "Nom confidentiel", whenDay, whenDay + 14 * hour,
            0, 0, bookings = listOf(Booking("stay", "Auberge privée", "Code secret", confirmed = true)), id = i + 1)
    }

    init {
        transaction {
            exec("UPDATE events SET start_date_time=NOW()+interval '1 hour',end_date_time=NOW()+interval '7 days',status=2 WHERE id_event=$event")
        }
        days.forEachIndexed { index, day -> trip.plan(event, owner, TripChange(index, day.date, day)) }
    }

    fun view(user: Int = owner) = store.view(event, user)
    fun change(c: VoyageChange, user: Int = owner) = store.change(event, user, c)
    fun add(name: String, kind: String, from: Int, to: Int, capacity: Int? = null, meters: Int = 0): Int {
        val service = Service(day = if (from >= 24) 2 else 1, name = name, kind = kind, start = start + from * hour,
            end = start + to * hour, offset = 60, endOffset = 120, capacity = capacity, meters = meters,
            activity = "road", pause = if (kind == "ride") 15 else 0)
        return change(VoyageChange("service", view().revision, service = service)).services.single { it.name == name }.id
    }
}

class VoyageTest : IntegrationSpec({
    test("weighted splitting interpolates sparse routes, preserves missing altitude and recomputes moved stops") {
        val split = Split(listOf(listOf(0.0, 0.0, 0.0), listOf(1.0, 0.0, 900.0), listOf(2.0, 0.0, 900.0)),
            2, "road", 180, 15.0)
        val days = split.distribute().stages
        (days.first().meters < days.last().meters) shouldBe true
        days.first().line.last() shouldBe days.last().line.first()
        days.sumOf { it.ascent!! } shouldBe 900
        val moved = split.copy(points = split.points.map { it.take(2) }, stops = listOf(95000), range = 110000).distribute()
        moved.stages.first().ascent shouldBe null
        moved.stages.first().overRange shouldBe false
        moved.stages.last().overRange shouldBe true
        moved.stages.last().start shouldBe 95000
        shouldThrow<IllegalArgumentException> { split.copy(stops = listOf(999999)).distribute() }
    }

    test("two riders competing for a bed retain their meal and a targeted offer can be declined or accepted") {
        onPremiseTestApp { client ->
            startApplication()
            val w = Weekend()
            val dinner = w.add("Dîner", "meal", 11, 12)
            val bed = w.add("Lit", "stay", 13, 23, 1)
            val lunch = w.add("Déjeuner", "meal", 28, 29)
            val path = "/api/events/${w.event}/voyage"
            client.get(path) { auth(UserStore.user3) }.status shouldBe HttpStatusCode.Forbidden
            val v = client.get(path) { auth(UserStore.user1) }.body<VoyageView>()
            val choice = VoyageChange("join", v.revision, participation = Choice(dinner, bed, listOf(dinner, bed)))
            shouldThrow<IllegalArgumentException> { w.change(choice.copy(participation = Choice(dinner, bed, listOf(lunch)))) }
            w.change(choice)
            val other = client.post(path) {
                auth(UserStore.user2)
                contentType(ContentType.Application.Json)
                setBody(choice)
            }.body<VoyageView>()
            other.services.first().confirmed shouldBe 2
            other.services[1].mine shouldBe "waiting"
            other.services[1].members.isEmpty() shouldBe true
            val release = choice.copy(revision = other.revision, participation = Choice(dinner, dinner, listOf(dinner)))
            val updated = w.change(release)
            val offer = VoyageChange("offer", updated.revision, id = bed, expires = w.start)
            shouldThrow<TripDenied> { w.change(offer, w.rider) }
            val proposed = w.change(offer)
            proposed.services[1].offered shouldBe 1
            val declined = w.change(VoyageChange("decline", proposed.revision, id = bed), w.rider)
            declined.services.first().mine shouldBe "confirmed"
            declined.services[1].offered shouldBe 0
            val confirmed = w.change(choice.copy(revision = declined.revision), w.rider)
            confirmed.services[1].mine shouldBe "confirmed"
            val night = Service(id = dinner, day = 1, name = "Dîner", kind = "meal",
                start = w.start + 11 * hour, end = w.start + 24 * hour, offset = 60, endOffset = 120, activity = "road")
            shouldThrow<TripConflict> { w.change(VoyageChange("service", confirmed.revision, service = night)) }
            val waiting = w.change(choice.copy(revision = confirmed.revision))
            waiting.services[1].mine shouldBe "waiting"
            val free = w.change(release.copy(revision = waiting.revision), w.rider)
            val invited = w.change(offer.copy(revision = free.revision))
            val final = w.change(VoyageChange("accept", invited.revision, id = bed))
            final.services[1].confirmed shouldBe 1
            final.services.first().confirmed shouldBe 2
        }
    }

    test("voluntary needs, separate kilometers and private gear follow attendance for each day") {
        onPremiseTestApp {
            startApplication()
            val w = Weekend()
            val ride = w.add("Montée", "ride", 0, 3, meters = 50000)
            w.add("Train", "train", 4, 5, meters = 90000)
            val walk = w.add("Marche", "walk", 25, 26, meters = 3000)
            val join = VoyageChange("join", w.view().revision, participation = Choice(ride, walk, listOf(ride, walk)))
            w.change(join)
            val rider = w.change(join, w.rider)
            rider.days.first().totals shouldBe mapOf("ride" to 50000)
            rider.days.last().totals shouldBe mapOf("walk" to 3000)
            val need = Need(1, "road", "water", 30000)
            w.change(VoyageChange("need", rider.revision, need = need), w.rider)
            val water = Supply(day = 1, activity = "road", kind = "water", name = "Fontaine", meters = 20000, backup = true)
            val status = w.change(VoyageChange("supply", w.view().revision, supply = water))
            status.needs.isEmpty() shouldBe true
            status.gaps.first() shouldBe Gap(1, "road", "water", 50000, 50000, 30000, 30000, 1)
            val kit = Gear(day = 1, name = "Tente", quantity = 1, personal = false)
            w.change(VoyageChange("gear", status.revision, gear = kit.copy(personal = true)), w.rider)
            w.change(VoyageChange("gear", w.view().revision, gear = kit))
            val both = w.change(VoyageChange("copyGear", w.view().revision, day = 1, target = 2, personal = false))
            both.gear.size shouldBe 2
            both.gear.forEach { w.change(VoyageChange("take", w.view().revision, id = it.id), w.rider) }
            w.change(join.copy(revision = w.view().revision, participation = Choice(ride, ride, listOf(ride))), w.rider)
            val assigned = w.view().gear
            assigned[0].carrier shouldBe w.rider
            assigned[1].carrier shouldBe null
            assigned[1].grams shouldBe null
        }
    }

    test("ferry alternatives are simulations, day ids survive a move, draft loses names and assignments") {
        onPremiseTestApp {
            startApplication()
            val w = Weekend()
            w.add("Vélo", "ride", 0, 4)
            val ferry = w.add("Bac", "ferry", 5, 6)
            w.add("Autre", "ferry", 6, 8)
            val v = w.view()
            val plans = w.store.clock(w.event, w.owner,
                VoyageChange("clock", v.revision, ferry, limit = w.start + 4 * hour, margin = 30)).plans
            plans.size shouldBe 2
            plans.first().margin shouldBe -45
            plans.first().endOffset shouldBe 120
            plans.first().affected.contains("Auberge privée") shouldBe true
            w.view() shouldBe v
            val d = w.days.first()
            val later = d.copy(start = d.start + hour, finish = d.finish + hour, id = 9999)
            w.trip.plan(w.event, w.owner, TripChange(2, d.date, later)).days.first().id shouldBe 1
            val shifted = w.view()
            shifted.services.first().start shouldBe later.start
            transaction { exec("UPDATE events SET status=4 WHERE id_event=${w.event}") }
            val reuse = VoyageChange("reuse", shifted.revision, date = w.first.plusDays(60).toString())
            shouldThrow<TripDenied> { w.change(reuse, w.rider) }
            val draft = w.change(reuse).created!!
            val pending = w.store.view(draft, w.owner)
            pending.phase.name shouldBe "Pending"
            pending.days.first().bookings.isEmpty() shouldBe true
            pending.days.first().title shouldBe "Jour 1"
            pending.services.size shouldBe 3
            pending.services[1].name shouldBe "Traversée"
            pending.services.all { it.confirmed == 0 } shouldBe true
            shouldThrow<TripDenied> { w.store.view(draft, w.rider) }
            w.view().days.first().title shouldBe "Nom confidentiel"
        }
    }

    test("six full stays and two visitors give eight dinners, eight beds and six Sunday lunches") {
        onPremiseTestApp {
            startApplication()
            val w = Weekend()
            transaction {
                exec("""INSERT INTO users(id_user,email,username,password,status,scope,association,last_login)
                    SELECT n,'guest' || n || '@example.test','Guest ' || n,'',1,1,e.association,NOW()
                    FROM events e CROSS JOIN generate_series(8101,8106) n WHERE e.id_event=${w.event}""")
                exec("""INSERT INTO event_participations("user",event,role)
                    SELECT n,${w.event},1 FROM generate_series(8101,8106) n""")
            }
            val ride = w.add("Boucle", "ride", 0, 3)
            val saturday = w.add("Déjeuner samedi", "meal", 4, 5)
            val dinner = w.add("Dîner", "meal", 11, 12, 8)
            val stay = w.add("Nuit", "stay", 13, 23, 8)
            val sunday = w.add("Déjeuner dimanche", "meal", 28, 29)
            val ids = listOf(ride, saturday, dinner, stay, sunday)
            val revision = w.view().revision
            for (who in listOf(w.owner, w.rider) + (8101..8106)) {
                val choices = if (who >= 8105) ids.subList(1, 4) else ids
                w.change(VoyageChange("join", revision,
                    participation = Choice(choices.first(), choices.last(), choices)), who)
            }
            w.view().services.map { it.confirmed } shouldBe listOf(6, 8, 8, 8, 6)
            w.view(8105).participation?.services shouldBe listOf(saturday, dinner, stay)
            transaction {
                exec("""UPDATE event_participations SET joined_date_time=NOW()+INTERVAL '1 minute'
                    WHERE event=${w.event} AND "user"=8105""")
            }
            w.view(8105).participation shouldBe null
            w.view().services.map { it.confirmed } shouldBe listOf(6, 7, 7, 7, 6)
        }
    }

    test("a shared template carries only open located checks without contributors, media, reservations or free text") {
        onPremiseTestApp {
            startApplication()
            val w = Weekend()
            val route = transaction {
                (connection.connection as java.sql.Connection).createStatement().use { s ->
                    s.executeQuery("""WITH trace AS (
                        INSERT INTO journeys(name,creator,association,file)
                        SELECT 'Tracé du groupe',owner,association,'public-step' FROM events WHERE id_event=${w.event}
                        RETURNING id_journey
                    )
                    INSERT INTO event_journey_steps(event,journey,position,activity)
                    SELECT ${w.event},id_journey,1,'gravel' FROM trace RETURNING id_event_journey_step""").use { r ->
                        r.next()
                        r.getInt(1)
                    }
                }
            }
            val change = VoyageChange("applySplit", w.view().revision, step = route,
                split = Split(count = 2, minutes = 300, activity = "gravel"))
            val split = w.store.split(w.event, w.owner, change) {
                """{"type":"Feature","properties":{},"geometry":{"type":"LineString","coordinates":[[5,45],[5,46],[5,47]]}}"""
                    .encodeToByteArray()
            }
            val prepared = w.store.change(w.event, w.owner, change, split)
            prepared.stages.size shouldBe 2
            prepared.stages.first().changes shouldBe listOf("Auberge privée")
            transaction {
                exec("""INSERT INTO workshop_notes(event,step,author,kind,activity,source,posted,body,lon,lat,media,payload,resolved)
                    VALUES
                    (${w.event},$route,${w.rider},'mud','gravel','terrain',2,'Nom privé',5,45,'photo',decode('abcd','hex'),false),
                    (${w.event},$route,${w.rider},'barrier','mtb','club',2,'Accès libre',5,47,NULL,NULL,true),
                    (${w.event},$route,${w.rider},'works','road','club',2,'Pas de position',NULL,NULL,NULL,NULL,false)""")
                exec("""UPDATE event_participations SET role=2 WHERE event=${w.event} AND "user"=${w.rider}""")
                exec("UPDATE events SET status=4 WHERE id_event=${w.event}")
            }
            val summary = w.store.template(w.event, w.rider, VoyageChange("template", prepared.revision))
            summary.days.map { it.checks } shouldBe listOf(1, 0)
            val reused = w.change(VoyageChange("reuse", prepared.revision, date = w.first.plusDays(60).toString()), w.rider)
            val draft = reused.created!!
            val ready = w.store.view(draft, w.rider)
            ready.stages.size shouldBe 2
            ready.stages.all { it.changes.isEmpty() && it.step != route } shouldBe true
            transaction {
                val sql = connection.connection as java.sql.Connection
                val room = WorkshopRoom(sql, sql.rideSession(draft, w.rider, true), true)
                val check = room.notes().single()
                check.kind shouldBe "mud"
                check.point shouldBe listOf(5.0,45.0)
                check.author shouldBe "Modèle de voyage"
                check.expires shouldBe check.at
                check.media shouldBe null
                check.text.contains("privé") shouldBe false
                check.step shouldBe ready.steps.single().id
                sql.createStatement().use { s ->
                    s.executeQuery("""SELECT author,checked_by,client_id,payload FROM workshop_notes WHERE event=$draft""").use { r ->
                        r.next()
                        for (i in 1..4) r.getObject(i) shouldBe null
                    }
                }
                room.note(WorkshopChange("update", id = check.id, kind = check.kind, revision = check.revision,
                    resolved = true, text = "Passage vérifié"))
                val current = room.notes().single()
                current.resolved shouldBe true
                (current.expires > current.at) shouldBe true
                exec("""INSERT INTO event_participations("user",event,role) VALUES (${w.owner},$draft,1)""")
            }
            shouldThrow<TripDenied> { w.store.view(draft, w.owner) }
            shouldThrow<TripDenied> { w.trip.plan(draft, w.owner) }
            transaction { exec("""UPDATE event_participations SET role=2 WHERE event=$draft AND "user"=${w.owner}""") }
            w.store.view(draft, w.owner).manager shouldBe true
        }
    }

    test("older day editors cannot silently remove private documents or confirmed services") {
        onPremiseTestApp { client ->
            startApplication()
            val w = Weekend()
            val folder = DocumentStore(transaction { db })
            val ticket = DocumentChange("put", day = 2, title = "Train", kind = "ticket", format = "text",
                content = java.util.Base64.getEncoder().encodeToString("Billet nominatif".toByteArray()))
            folder.folder(w.event, w.rider, ticket)
            suspend fun remove(c: TripChange) = client.post("/api/events/${w.event}/trip") {
                auth(UserStore.user1)
                contentType(ContentType.Application.Json)
                setBody(c)
            }.status
            val second = TripChange(2, w.days.last().date)
            remove(second) shouldBe HttpStatusCode.Conflict
            folder.folder(w.event, w.rider).items.size shouldBe 1
            val dinner = w.add("Repas", "meal", 11, 12)
            w.change(VoyageChange("join", w.view().revision,
                participation = Choice(dinner, dinner, listOf(dinner))), w.rider)
            val first = TripChange(2, w.days.first().date)
            remove(first) shouldBe HttpStatusCode.Conflict
            w.view().services.single().confirmed shouldBe 1
            remove(first.copy(confirmRemoval = true)) shouldBe HttpStatusCode.OK
            w.view().services.isEmpty() shouldBe true
            folder.folder(w.event, w.rider).items.size shouldBe 1
            remove(second.copy(revision = 3, confirmRemoval = true)) shouldBe HttpStatusCode.OK
            folder.folder(w.event, w.rider).items.isEmpty() shouldBe true
        }
    }
})
