package hollybike.api

import hollybike.api.base.*
import hollybike.api.routing.controller.RecordingReceipt
import hollybike.api.services.*
import hollybike.api.services.group.BoardChange
import hollybike.api.services.group.PlanTrack
import hollybike.api.services.places.PlaceChange
import hollybike.api.services.places.PlaceDetail
import hollybike.api.services.places.PlaceInput
import hollybike.api.services.rider.*
import hollybike.api.stores.UserStore
import hollybike.api.types.event.*
import hollybike.api.types.lists.TLists
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import kotlinx.serialization.json.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import kotlin.time.Clock
import kotlin.time.Duration.Companion.days

class ActivityApiTest : IntegrationSpec({
    test("club sections, practice-specific plans, revocable public difficulty and private cycle records") {
        onPremiseTestApp { client ->
            val owner = UserStore.user1
            val rider = UserStore.user2
            val other = UserStore.user3
            val admin = UserStore.admin1
            suspend fun edit(change: SectionEdit, who: Pair<Int, String> = admin) = client.patch("/api/sections") {
                auth(who)
                contentType(ContentType.Application.Json)
                setBody(change)
            }
            val create = SectionEdit("save", name = "Cyclistes", activities = listOf("gravel"), leaders = listOf(rider.first))
            edit(create, owner).status shouldBe HttpStatusCode.Forbidden
            edit(create.copy(leaders = listOf(other.first))).status shouldBe HttpStatusCode.BadRequest
            val section = edit(create).body<ClubSections>().sections.single()
            section.leaders shouldBe listOf(rider.first)
            val mute = SectionEdit("subscribe", id = section.id, value = false)
            edit(mute, other).status shouldBe HttpStatusCode.NotFound
            edit(mute, rider).body<ClubSections>().sections.single().subscribed shouldBe false
            edit(create.copy(id = section.id, leaders = listOf(owner.first))).body<ClubSections>()
                .sections.single().subscribed shouldBe true
            client.get("/api/sections") { auth(rider) }.body<ClubSections>().sections.single().subscribed shouldBe false
            val draft = TCreateEvent("Sur les pistes", startDate = Clock.System.now() + 2.days, activity = "gravel", sectionId = section.id)
            suspend fun event(input: TCreateEvent) = client.post("/api/events") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(input)
            }
            event(draft.copy(activity = "moto")).status shouldBe HttpStatusCode.BadRequest
            val created = event(draft).body<TEvent>()
            created.activity shouldBe "gravel"
            created.sectionId shouldBe section.id
            val path = "/api/events/${created.id}"
            val link = "$path/difficulty-link"
            client.post(link) { auth(owner) }.status shouldBe HttpStatusCode.Forbidden
            val cards = client.get("/api/events?sectionId=${section.id}&activity=gravel") { auth(owner) }
                .body<TLists<TEventPartial>>()
            cards.data.single().id shouldBe created.id
            client.get("/api/events?sectionId=${section.id}&activity=moto") { auth(owner) }
                .body<TLists<TEventPartial>>().data shouldBe emptyList()
            val journey = transaction {
                (connection.connection as Connection).prepareStatement("""
                    INSERT INTO journeys(name,creator,association)
                    SELECT 'Les pistes',owner,association FROM events WHERE id_event=? RETURNING id_journey
                """).use {
                    it.setInt(1, created.id)
                    it.executeQuery().use { r -> check(r.next()); r.getInt(1) }
                }
            }
            val difficulty = Difficulty("moderate", "easy", 500, 3000, 3600, "Notes réservées au club")
            val step = client.post("$path/journey-steps") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(TCreateEventJourneyStep(journey, difficulty = difficulty))
            }.body<TEventJourneyStepsState>().journeySteps.single()
            step.activity shouldBe "gravel"
            step.difficulty shouldBe difficulty
            client.patch("$path/schedule") { auth(owner) }.status shouldBe HttpStatusCode.OK
            val token = client.post(link) { auth(owner) }.body<DifficultyLink>().token
            val preview = "/api/difficulty/$token"
            client.get(preview).body<PublicDifficulty>().steps.single().difficulty shouldBe difficulty.copy(note = null)
            client.delete(link) { auth(owner) }.status shouldBe HttpStatusCode.NoContent
            client.get(preview).status shouldBe HttpStatusCode.NotFound
            val route = PlanTrack(listOf(listOf(5.0,45.0,0.0), listOf(5.01,45.0,790.0)), emptyList())
            suspend fun plan(track: PlanTrack) = client.patch("$path/group/board") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(BoardChange("preparePlan", step = step.id, version = 0, meeting = "Pause",
                    extraMeters = 35, extraSeconds = 12, track = track))
            }
            plan(route).status shouldBe HttpStatusCode.BadRequest
            plan(route.copy(activity = "gravel")).status shouldBe HttpStatusCode.OK
            client.get("$path/group/board/plan/${step.id}/1") { auth(owner) }.body<PlanTrack>().activity shouldBe "gravel"
            client.post("/api/places") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(PlaceChange("create", place = PlaceInput("Fontaine", "water", listOf(5.0, 45.0))))
            }.body<PlaceDetail>().item.category shouldBe "water"

            suspend fun garage(change: GarageEdit) = client.post("/api/rider?garage=2") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(change)
            }
            val moto = garage(GarageEdit("save", spec = Motorcycle("Moto", "Essai"))).body<Logbook>().bikes.single().id
            val cycle = buildJsonObject { put("activity", "gravel"); put("name", "Location") }
            val fixes = List(16) { i -> listOf(1000000L + i * 5000L, 500000L + i * 20L, 4500000L, 1000L, 25L, 320L) }
            val record = OfflineRecording(owner.first, created.id, step.id, fixes, 0, activity = "gravel", cycle = cycle)
            val journal = PersonalRide("Pistes", "gpx", 0, 230, 75, 0, null, emptyList(), fixes, "gravel", cycle)
            val privatePath = "/api/rider/personal/1700000000000"
            suspend fun sync(ride: PersonalRide, revision: Int) = client.post(privatePath) {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(PersonalWrite(owner.first, revision, ride))
            }
            sync(journal, 0).status shouldBe HttpStatusCode.OK
            sync(journal.copy(bike = moto), 1).status shouldBe HttpStatusCode.BadRequest
            sync(journal.copy(activity = "road", cycle = null), 1).status shouldBe HttpStatusCode.OK
            client.get(privatePath) { auth(owner) }.body<PersonalDetail>().ride?.activity shouldBe "road"
            client.get(privatePath) { auth(rider) }.status shouldBe HttpStatusCode.NotFound
            val summary = "/api/rider/personal?summary=1"
            val card = client.get(summary) { auth(owner) }.body<PersonalPage>().rides.single()
            card.id shouldBe "1700000000000"
            card.activity shouldBe "road"
            card.date shouldBe fixes.first().first()
            client.get(summary) { auth(rider) }.body<PersonalPage>().rides shouldBe emptyList()
            suspend fun correct() = client.post("$privatePath/correct") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(PersonalCorrection(owner.first, card.revision, "gravel", 0, cycle))
            }
            correct().body<CorrectionReceipt>().revision shouldBe 3
            correct().status shouldBe HttpStatusCode.Conflict
            client.get(privatePath) { auth(owner) }.body<PersonalDetail>().ride shouldBe journal
            suspend fun upload(rec: OfflineRecording) = client.post("/api/rider/recordings") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(rec)
            }
            upload(record.copy(activity = "moto", bike = moto, cycle = null)).status shouldBe HttpStatusCode.Conflict
            val saved = upload(record).body<RecordingReceipt>()
            val item = client.get("/api/rider?garage=2") { auth(owner) }.body<Logbook>().records.single { it.id == saved.journey }
            item.bike shouldBe 0
            item.activity shouldBe "gravel"
            item.cycle shouldBe cycle
            garage(GarageEdit("assign", moto, saved.journey)).status shouldBe HttpStatusCode.Forbidden
            garage(GarageEdit("correct", moto, saved.journey, activity = "moto")).body<Logbook>()
                .records.single { it.id == saved.journey }.bike shouldBe moto
            garage(GarageEdit("correct", 0, saved.journey, activity = "gravel", cycle = cycle)).body<Logbook>()
                .records.single { it.id == saved.journey }.bike shouldBe 0
            client.get("/api/rider/maintenance/$moto") { auth(owner) }.body<MaintenanceResult>().book?.meters shouldBe 0L
        }
    }
})
