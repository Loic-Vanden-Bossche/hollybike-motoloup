package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.trip.*
import hollybike.api.stores.EventStore
import hollybike.api.stores.UserStore
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.time.LocalDate
import java.time.ZoneOffset

class TripTest : IntegrationSpec({
    test("only joined organizers schedule days, rooms stay private and edits are versioned") {
        onPremiseTestApp { client ->
            val event = EventStore.event2Asso1User1.id
            val path = "/api/events/$event/trip"
            val owner = UserStore.user1
            val rider = UserStore.user2
            suspend fun load(who: Pair<Int, String> = owner) = client.get(path) { auth(who) }
            suspend fun save(change: TripChange, who: Pair<Int, String> = owner) = client.post(path) {
                auth(who)
                contentType(ContentType.Application.Json)
                setBody(change)
            }
            load(UserStore.user3).status shouldBe HttpStatusCode.Forbidden
            val plan = load().body<TripPlan>()
            plan.manager shouldBe true
            plan.days.isEmpty() shouldBe true
            val step = transaction {
                (connection.connection as java.sql.Connection).prepareStatement("""
                    WITH route AS (
                        INSERT INTO journeys(name,creator,association)
                        SELECT 'Test',owner,association FROM events WHERE id_event=$event RETURNING id_journey
                    )
                    INSERT INTO event_journey_steps(event,journey,position)
                    SELECT $event,id_journey,1 FROM route RETURNING id_event_journey_step
                """.trimIndent()).use { stmt -> stmt.executeQuery().use { r -> r.next(); r.getInt(1) } }
            }
            val rooms = plan.members.entries.map { Room("Chambre " + it.value, listOf(it.key)) }
            val date = LocalDate.now(ZoneOffset.UTC)
            val hour = 3600000L
            val start = date.atStartOfDay().toInstant(ZoneOffset.UTC).toEpochMilli() + 9 * hour
            val day = TripDay(date.toString(), "Grandes Alpes", start, start + 10 * hour, 0, 0, 12005, listOf(step),
                listOf(Booking("food", "Chalet", at = start + 3 * hour), Booking("stay", "Auberge", confirmed = true)), rooms)
            val create = TripChange(0, day.date, day)
            save(create, rider).status shouldBe HttpStatusCode.Forbidden
            for (bad in listOf(
                day.copy(steps = listOf(-1)), day.copy(steps = listOf(step, step)), day.copy(budget = -1),
                day.copy(rooms = rooms + Room("B", rooms.first().guests)), day.copy(rooms = listOf(Room("X", listOf("0")))),
                day.copy(bookings = emptyList()), day.copy(finish = start), day.copy(start = start - 4 * 24 * hour),
                day.copy(bookings = day.bookings + Booking("food", "Trop tôt", at = start - hour)),
            )) save(create.copy(day = bad)).status shouldBe HttpStatusCode.BadRequest
            val stored = save(create).body<TripPlan>()
            stored.days.single() shouldBe day.copy(id = 1)
            stored.revision shouldBe 1
            save(create).status shouldBe HttpStatusCode.Conflict
            val participant = load(rider).body<TripPlan>()
            participant.manager shouldBe false
            participant.members.values.toList() shouldBe listOf("user2")
            participant.days.single().rooms.single().name shouldBe "Chambre user2"
            val shared = day.copy(id = 1, rooms = listOf(Room("A", plan.members.keys.toList())))
            save(TripChange(1, day.date, shared)).status shouldBe HttpStatusCode.OK
            load(rider).body<TripPlan>().members shouldBe plan.members
            // Event 2 spans yesterday to tomorrow. Pick a second full window within it.
            val tomorrow = java.time.Instant.now().toEpochMilli() >= start
            val otherDate = if (tomorrow) date.plusDays(1) else date.minusDays(1)
            val otherStart = otherDate.atStartOfDay().toInstant(ZoneOffset.UTC).toEpochMilli() +
                (if (tomorrow) 5 else 16) * hour
            val extra = day.copy(date = otherDate.toString(), start = otherStart, finish = otherStart + hour,
                bookings = emptyList(), rooms = emptyList())
            save(TripChange(2, extra.date, extra)).status shouldBe HttpStatusCode.BadRequest
            val rest = extra.copy(id = 3, steps = emptyList(), budget = null)
            save(TripChange(2, rest.date, rest)).body<TripPlan>().days shouldBe listOf(shared, rest).sortedBy { it.date }
            save(TripChange(3, rest.date)).body<TripPlan>().days shouldBe listOf(shared)
            transaction { exec("DELETE FROM event_journey_steps WHERE id_event_journey_step=$step") }
            load().body<TripPlan>().days.single().steps.isEmpty() shouldBe true
            save(TripChange(4, day.date)).body<TripPlan>().days.isEmpty() shouldBe true
        }
    }
})
