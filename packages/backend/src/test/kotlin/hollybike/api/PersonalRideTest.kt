package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.OfflineRecording
import hollybike.api.services.rider.*
import hollybike.api.stores.UserStore
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.transactions.transaction

private val sampleRide = PersonalRide(
    "Vers le lac", "free", 0, 115, 10, 5, null, listOf(2, 4),
    listOf(
        listOf(1000L, 593000, 4555500, 3400, 80, -1),
        listOf(6000L, 593050, 4555550, 3450, 45, 870),
        listOf(90000L, 593100, 4555600, 3450, 45, 960),
        listOf(95000L, 593150, 4555620, 3450, 45, 1020),
    )
)
private val sensorRide = sampleRide.copy(fixes = sampleRide.fixes.mapIndexed { i, p ->
    when (i) {
        0 -> p + 0L
        1 -> p + 3500L
        else -> p
    }
})

class PersonalRideValidationTest : FunSpec({
    test("older phone journals retain null bike, unavailable speed and an empty final section") {
        sampleRide.validate()
        sampleRide.copy(bike = null, mode = "destination", destination = "Le lac").validate()
    }
    test("only private rides may have a bounded, optional linear acceleration sample") {
        sensorRide.validate()
        shouldThrow<IllegalArgumentException> { OfflineRecording(1, 2, null, sensorRide.fixes).samples() }
        for (extra in listOf(listOf(-1L), listOf(3501L), listOf(1L, 2L))) {
            shouldThrow<IllegalArgumentException> {
                sampleRide.copy(fixes = sampleRide.fixes.map { it + extra }).validate()
            }
        }
    }
    test("a full length private recording with sensor data fits in a single request") {
        val full = sampleRide.copy(
            fixes = List(16000) { listOf(1700000000000L + it * 2000, -18000000, -8500000, 120000, 1500, 15000, 3500) },
            breaks = (1..16000).toList(),
        )
        full.validate()
        val payload = Json.encodeToString(PersonalWrite(1, 0, full))
        (payload.encodeToByteArray().size <= PERSONAL_RIDE_BYTES) shouldBe true
    }
    test("reject malformed points, out-of-order sections and oversized journals") {
        for (invalid in listOf(
            sampleRide.copy(mode = "club"), sampleRide.copy(name = ""), sampleRide.copy(meters = -1),
            sampleRide.copy(breaks = listOf(3, 2)), sampleRide.copy(breaks = listOf(5)),
            sampleRide.copy(fixes = sampleRide.fixes.reversed()),
            sampleRide.copy(fixes = List(16001) { sampleRide.fixes.first() }),
            sampleRide.copy(fixes = sampleRide.fixes.take(2) + listOf(listOf(11000L, 0, 0, 0, 0, -2))),
        )) shouldThrow<IllegalArgumentException> { invalid.validate() }
    }
})

class PersonalRideTest : IntegrationSpec({
    test("private sync is owner-only, idempotent and inaccessible from the club") {
        onPremiseTestApp { client ->
            val owner = UserStore.user1
            val root = "/api/rider/personal"
            val id = 1798500000000000L
            val path = "$root/$id"
            val upload = PersonalWrite(owner.first, 0, sensorRide)
            suspend fun save(change: PersonalWrite = upload, who: Pair<Int, String> = owner, url: String = path) =
                client.post(url) {
                    auth(who)
                    contentType(ContentType.Application.Json)
                    setBody(change)
                }
            suspend fun remove(who: Pair<Int, String> = owner, url: String = path) =
                client.post("$url/delete") {
                    auth(who)
                    contentType(ContentType.Application.Json)
                    setBody(PersonalDelete(owner.first))
                }
            val receipt = PersonalReceipt(owner.first, id, 1, false)
            client.get(root).status shouldBe HttpStatusCode.Unauthorized
            save(url = "$root/${Long.MAX_VALUE}").status shouldBe HttpStatusCode.BadRequest
            remove(url = "$root/8640000000000000001").status shouldBe HttpStatusCode.BadRequest
            save(upload.copy(ride = sampleRide.copy(breaks = listOf(9)))).status shouldBe HttpStatusCode.BadRequest
            save().body<PersonalReceipt>() shouldBe receipt
            save().body<PersonalReceipt>() shouldBe receipt
            val result = client.get(path) { auth(owner) }
            result.headers[HttpHeaders.CacheControl] shouldBe "no-store"
            result.body<PersonalDetail>() shouldBe PersonalDetail(owner.first, id, 1, false, sensorRide)
            client.get("/api/rider") { auth(owner) }.body<Logbook>().records.none { it.title == sampleRide.name } shouldBe true
            for (who in listOf(UserStore.user2, UserStore.admin1, UserStore.root)) {
                client.get(root) { auth(who) }.body<PersonalIndex>().rides shouldBe emptyList()
                client.get(path) { auth(who) }.status shouldBe HttpStatusCode.NotFound
                save(who = who).status shouldBe HttpStatusCode.Forbidden
                remove(who).status shouldBe HttpStatusCode.Forbidden
            }
            // Phone IDs are scoped by account, including when both clocks agree.
            save(upload.copy(owner = UserStore.user2.first), UserStore.user2).status shouldBe HttpStatusCode.OK
            val edit = upload.copy(ride = sensorRide.copy(bike = null))
            save(edit).status shouldBe HttpStatusCode.Conflict
            save(edit.copy(revision = 1)).body<PersonalReceipt>() shouldBe receipt.copy(revision = 2)
            save(edit.copy(revision = 1)).body<PersonalReceipt>() shouldBe receipt.copy(revision = 2)
            save(upload.copy(revision = 2, ride = sampleRide.copy(name = "Collision"))).status shouldBe HttpStatusCode.Conflict
            val deleted = receipt.copy(revision = 3, deleted = true)
            remove().body<PersonalReceipt>() shouldBe deleted
            remove().body<PersonalReceipt>() shouldBe deleted
            save().status shouldBe HttpStatusCode.Conflict
            save(upload.copy(revision = 3)).status shouldBe HttpStatusCode.Conflict
            client.get(path) { auth(owner) }.body<PersonalDetail>() shouldBe PersonalDetail(owner.first, id, 3, true, null)
            client.get(path) { auth(UserStore.user2) }.body<PersonalDetail>().ride shouldBe sensorRide
            val later = "$root/${id + 1}"
            remove(url = later).body<PersonalReceipt>() shouldBe receipt.copy(id = id + 1, deleted = true)
            save(url = later).status shouldBe HttpStatusCode.Conflict
            client.get("$root?after=$id") { auth(owner) }.body<PersonalIndex>() shouldBe
                PersonalIndex(owner.first, listOf(PersonalVersion(id + 1, 1, true)), false)
            transaction {
                exec("INSERT INTO rider_personal_rides (owner, ride_id, revision) SELECT ${owner.first}, i, 1 FROM generate_series(1,100) i")
            }
            val first = client.get(root) { auth(owner) }.body<PersonalIndex>()
            first.more shouldBe true
            first.rides.map { it.id } shouldBe (1L..100).toList()
            client.get("$root?after=100") { auth(owner) }.body<PersonalIndex>() shouldBe
                PersonalIndex(owner.first, listOf(PersonalVersion(id, 3, true), PersonalVersion(id + 1, 1, true)), false)
        }
    }
})
