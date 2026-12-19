package hollybike.api

import hollybike.api.base.*
import hollybike.api.routing.controller.RecordingReceipt
import hollybike.api.services.OfflineRecording
import hollybike.api.services.journey.*
import hollybike.api.stores.UserStore
import hollybike.api.types.journey.*
import hollybike.api.utils.EkfJourney
import hollybike.api.utils.EkfPositionSample
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import kotlinx.serialization.json.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import kotlin.time.Instant

class JourneyDebriefTest : IntegrationSpec({
    fun trace(points: List<Pair<Int, Int>>, seconds: List<Int> = points.indices.toList()) =
        Feature(properties = buildJsonObject {
            putJsonArray("coordTimes") {
                seconds.forEach { add(Instant.fromEpochSeconds(it.toLong()).toString()) }
            }
        }, geometry = LineString(points.map { (x, y) -> listOf(x / 111195.0, y / 111195.0) }))

    val straight = (0..20).map { it * 10 to 0 }
    val road = trace(straight + (1..12).map { 200 to it * 10 } + (1..14).map { 200 + it * 10 to 120 })
    test("count a left and right once across different sampling rates") {
        for (f in listOf(road, trace((road.geometry as LineString).coordinates
            .filterIndexed { i, _ -> i % 2 == 0 }.map { (it[0] * 111195).toInt() to (it[1] * 111195).toInt() }))) {
            val result = f.roadProfile()!!
            result.left shouldBe 1
            result.right shouldBe 1
            result.hairpins shouldBe 0
            result.sectors.sum() shouldBe 2
        }
    }

    test("a switchback is a single bend and a sparse recording cannot be called a straight road") {
        val turn = trace(straight + (1..2).map { 200 to it * 10 } + (1..18).map { 200 - it * 10 to 20 })
        turn.roadProfile()!!.let {
            it.left shouldBe 1
            it.hairpins shouldBe 1
        }
        trace(listOf(0 to 0, 1000 to 0, 0 to 0)).roadProfile()!!.left shouldBe null
        trace(straight).copy(properties = null).roadProfile()!!.let {
            it.moving shouldBe null
            it.left shouldBe 0
        }
    }

    test("split rolling time, short stops, minute-long pauses and lost GPS time") {
        val points = straight + List(7) { 200 to 0 } + listOf(210 to 0, 210 to 0, 220 to 0)
        val times = straight.indices.toList() + (30..90 step 10) + listOf(91, 96, 296)
        trace(points, times).roadProfile()!!.let {
            it.moving shouldBe 21
            it.stopped shouldBe 75
            it.pauses shouldBe 1
            it.unknown shouldBe 200
        }
    }

    test("a moving start accepts good positions but still rejects a GPS spike") {
        for (interval in listOf(1, 5)) {
            val points = (0..60 step interval).map { second ->
                val lon = if (second == 30) 7.0 else 5.98 + second * .00012
                EkfPositionSample(second * 1000L, 45.3, lon, 4.0, 9.4)
            }
            val (filtered, _) = EkfJourney.smoothTrajectory(points)
            (filtered.last().x - filtered.first().x in 550.0..575.0) shouldBe true
            (filtered[30 / interval].x in 270.0..295.0) shouldBe true
        }
    }

    test("synchronizing a recording saves its profile before the first debrief request") {
        onPremiseTestApp { client ->
            startApplication()
            val event = transaction {
                val id = (connection.connection as java.sql.Connection).createStatement().use { stmt ->
                    stmt.executeQuery("""INSERT INTO events(name,association,status,owner,start_date_time)
                        VALUES ('Route des crêtes',2,4,2,NOW()) RETURNING id_event""").use { it.next(); it.getInt(1) }
                }
                exec("""INSERT INTO event_participations("user",event,role) VALUES (2,$id,2)""")
                id
            }
            val points = (0..60).map { i ->
                listOf(1720000000000L + i * 1000, 598000L + i * 12, 4530000L, 4000L + i, 40L, 940L)
            }
            val receipt = client.post("/api/rider/recordings") {
                auth(UserStore.user1)
                contentType(ContentType.Application.Json)
                setBody(OfflineRecording(2, event, null, points))
            }.body<RecordingReceipt>()
            transaction {
                exec("SELECT road_profile FROM users_journeys WHERE id_user_journey=${receipt.journey}") {
                    it.next()
                    Json.decodeFromString<RoadProfile>(it.getString(1)).moving
                } shouldBe 60
            }
            val row = client.get("/api/user-journeys/${receipt.journey}/debrief") {
                auth(UserStore.user1)
            }.body<List<RideSummary>>().single()
            row.mine shouldBe true
            row.road!!.left shouldBe 0
            row.road.stopped shouldBe 0
            (row.distance!! in 550.0..575.0) shouldBe true
        }
    }

    test("old tracks are analysed once, limited to joined members and exactly the same event step") {
        onPremiseTestApp { client ->
            startApplication()
            val db = transaction { db }
            val ids = transaction(db) {
                fun id(sql: String) = (connection.connection as java.sql.Connection).createStatement().use { stmt ->
                    stmt.executeQuery(sql).use { it.next(); it.getInt(1) }
                }
                val event = id("""INSERT INTO events(name,association,status,owner,start_date_time)
                    VALUES ('Lacets',2,1,2,NOW()) RETURNING id_event""")
                fun step(i: Int): Int {
                    val journey = id("""INSERT INTO journeys(name,creator,association)
                        VALUES ('Col',2,2) RETURNING id_journey""")
                    return id("""INSERT INTO event_journey_steps(event,journey,position)
                        VALUES ($event,$journey,$i) RETURNING id_event_journey_step""")
                }
                val a = step(1)
                val b = step(2)
                fun participate(who: Int) = id("""INSERT INTO event_participations("user",event,role)
                    VALUES ($who,$event,1) RETURNING id_participation""")
                val me = participate(2)
                val peer = participate(3)
                fun ride(who: Int, participation: Int, step: Int?): Int {
                    val result = id("""INSERT INTO users_journeys("user",event,event_journey_step,journey,total_distance)
                        VALUES ($who,$event,$step,'test/track',460) RETURNING id_user_journey""")
                    if (step != null) exec("""INSERT INTO event_participation_step_journeys
                        (event_participation,event_journey_step,journey) VALUES ($participation,$step,$result)""")
                    else exec("UPDATE event_participations SET journey=$result WHERE id_participation=$participation")
                    return result
                }
                listOf(ride(2, me, a), ride(3, peer, a), ride(3, peer, b), ride(2, me, null), ride(3, peer, null), peer)
            }
            var reads = 0
            val store = JourneyDebrief(db) { reads++; road.toJson().encodeToByteArray() }
            store.read(2, ids[0]).map { it.id } shouldBe ids.take(2)
            store.read(2, ids[1]).first().road!!.left shouldBe 1
            reads shouldBe 2
            store.read(2, ids[3]).map { it.id } shouldBe ids.subList(3,5)
            val path = "/api/user-journeys/${ids[0]}/debrief"
            suspend fun view(user: Pair<Int, String>) = client.get(path) { auth(user) }
            val data = view(UserStore.user2).body<List<RideSummary>>()
            data.map { it.mine } shouldBe listOf(false, true)
            data.first().road!!.right shouldBe 1
            view(UserStore.user3).status shouldBe HttpStatusCode.NotFound
            view(UserStore.admin1).status shouldBe HttpStatusCode.NotFound
            transaction(db) { exec("UPDATE event_participations SET is_joined=false WHERE id_participation=${ids.last()}") }
            view(UserStore.user2).status shouldBe HttpStatusCode.NotFound
            view(UserStore.user1).body<List<RideSummary>>().size shouldBe 1
        }
    }
})
