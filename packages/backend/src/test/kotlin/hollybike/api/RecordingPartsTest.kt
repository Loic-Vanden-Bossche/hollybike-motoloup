package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.*
import hollybike.api.services.rider.Outline
import hollybike.api.services.rider.PersonalRide
import hollybike.api.services.rider.PersonalWrite
import hollybike.api.stores.UserStore
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.security.MessageDigest
import java.util.Base64
import java.util.HexFormat

class RecordingPartsTest : IntegrationSpec({
    val owner = UserStore.user1
    val path = "/api/rider/recordings/parts"
    fun header(bytes: ByteArray, personal: Long = 0) = RecordingPart(owner.first,
        HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(bytes)), bytes.size, "status", personal)
    fun packet(header: RecordingPart, bytes: ByteArray, index: Int): RecordingPart {
        val chunk = bytes.copyOfRange(index * PART_BYTES, minOf((index + 1) * PART_BYTES, bytes.size))
        return header.copy(action = "part", index = index, payload = Base64.getEncoder().encodeToString(chunk))
    }
    fun track() = List(40000) { i ->
        val second = i >= 20000
        listOf(1720000000000L + i * 2000L + if (second) 3600000L else 0L,
            500000L + i + if (second) 100000L else 0L, 4500000L, 4000L, 40L, 40L)
    }

    test("40k fixes, interrupted transfer, lost final reply, one segmented club journey and no live positions") {
        onPremiseTestApp { client ->
            startApplication()
            val event = transaction {
                val id = (connection.connection as java.sql.Connection).createStatement().use { stmt ->
                    stmt.executeQuery("""INSERT INTO events(name,association,status,owner,start_date_time)
                        VALUES ('Belledonne',2,4,2,NOW()) RETURNING id_event""").use { it.next(); it.getInt(1) }
                }
                exec("""INSERT INTO event_participations("user",event,role) VALUES (2,$id,2)""")
                id
            }
            val ride = OfflineRecording(owner.first, event, null, track())
            val bytes = Json.encodeToString(ride).encodeToByteArray()
            val head = header(bytes)
            suspend fun send(body: RecordingPart, who: Pair<Int,String> = owner) = client.post(path) {
                auth(who); contentType(ContentType.Application.Json); setBody(body)
            }
            send(head, UserStore.user2).status shouldBe HttpStatusCode.Forbidden
            val start = packet(head, bytes, 0)
            repeat(2) { send(start).body<PartProgress>().received shouldBe listOf(0) }
            send(head.copy(action = "finish")).status shouldBe HttpStatusCode.Conflict
            send(head.copy(owner = UserStore.user2.first), UserStore.user2).body<PartProgress>().received shouldBe emptyList()
            val progress = send(head).body<PartProgress>()
            for (index in (0 until head.count) - progress.received.toSet()) {
                send(packet(head, bytes, index)).status shouldBe HttpStatusCode.OK
            }
            val receipt = send(head.copy(action = "finish")).body<PartProgress>()
            send(head).body<PartProgress>() shouldBe receipt
            send(head.copy(action = "finish")).body<PartProgress>() shouldBe receipt
            transaction {
                exec("SELECT id_user_journey,rider_outline,total_distance,total_time FROM users_journeys WHERE event=$event") {
                    it.next() shouldBe true
                    it.getInt(1) shouldBe receipt.journey
                    Json.decodeFromString<Outline>(it.getString(2)).lines.size shouldBe 2
                    (it.getDouble(3) in 30000.0..33000.0) shouldBe true
                    it.getLong(4) shouldBe 79996L
                    it.next() shouldBe false
                }
                exec("SELECT count(*) FROM users_events_positions WHERE event=$event") { it.next(); it.getInt(1) } shouldBe 0
                exec("SELECT count(*) FROM recording_parts") { it.next(); it.getInt(1) } shouldBe 0
            }
        }
    }

    test("a private journal keeps all 40k samples under a single revision, isolated from club and other riders") {
        onPremiseTestApp { client ->
            val privateRide = PersonalRide("Le col", "free", 0, 31450, 79996, 0, null, listOf(20000), track())
            val bytes = Json.encodeToString(PersonalWrite(owner.first, 0, privateRide)).encodeToByteArray()
            val head = header(bytes, 1720000000000000L)
            suspend fun send(body: RecordingPart) = client.post(path) {
                auth(owner); contentType(ContentType.Application.Json); setBody(body)
            }
            for (index in (0 until head.count).reversed()) {
                send(packet(head, bytes, index)).status shouldBe HttpStatusCode.OK
            }
            val receipt = send(head.copy(action = "finish")).body<PartProgress>()
            receipt.revision shouldBe 1
            receipt.id shouldBe head.personal
            send(head).body<PartProgress>() shouldBe receipt
            send(head.copy(personal = 0)).body<PartProgress>().received shouldBe emptyList()
            transaction {
                exec("SELECT jsonb_array_length(journal::jsonb->'fixes') FROM rider_personal_rides") {
                    it.next(); it.getInt(1)
                } shouldBe 40000
            }
        }
    }
})
