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
import kotlinx.coroutines.*
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import kotlin.time.Instant

class RideBoardExtensionTest : FunSpec({
    val start = 1_000L
    val finish = 61_000L
    val initial = RideTiming(start, finish, finish)
    val extend = BoardChange("extend", minutes = 60, expectedFinish = finish)
    val extended = initial.changed(extend, start, true)
    val approve = BoardChange("allowExtra", expectedFinish = extended.finish, value = true)

    test("a bounded extension must be based on the active deadline") {
        shouldThrow<GroupDenied> { initial.changed(extend, start, false) }
        shouldThrow<GroupConflict> { initial.changed(extend, finish, true) }
        shouldThrow<GroupConflict> { initial.changed(extend, start - 1, true) }
        shouldThrow<GroupConflict> { extended.changed(extend, start, true) }
        shouldThrow<IllegalArgumentException> { initial.changed(extend.copy(minutes = 15), start, true) }
        shouldThrow<GroupConflict> { initial.changed(approve.copy(expectedFinish = finish), start, false) }
        val two = extended.changed(extend.copy(expectedFinish = extended.finish), start, true)
        val three = two.changed(extend.copy(expectedFinish = two.finish), start, true)
        three.finish shouldBe finish + 180 * 60_000L
        shouldThrow<GroupConflict> { three.changed(extend.copy(expectedFinish = three.finish, minutes = 30), start, true) }
    }

    test("the timestamp of a fix and its receipt must belong to the same uninterrupted consent") {
        extended.sharingUntil shouldBe finish
        extended.permits(start, start, start) shouldBe true
        extended.permits(start, start + 5, start + 1) shouldBe false
        extended.permits(start - 1, start, 0) shouldBe false
        extended.permits(start + 1, start, 0) shouldBe false
        extended.permits(finish - 1, finish, 0) shouldBe false
        val accepted = extended.changed(approve, start, false)
        accepted.permits(finish - 1, finish, 0) shouldBe true
        accepted.permits(finish, accepted.finish, 0) shouldBe false
        val revoked = accepted.changed(approve.copy(value = false), finish + 5, false)
        revoked.permits(finish, finish + 6, 0) shouldBe false
        val renewed = revoked.changed(approve, finish + 10, false)
        renewed.permits(finish + 9, finish + 11, 0) shouldBe false
        renewed.permits(finish + 10, finish + 11, 0) shouldBe true
        val again = renewed.changed(extend.copy(expectedFinish = renewed.finish), finish + 12, true)
        again.sharingUntil shouldBe renewed.finish
        val renewedAgain = again.changed(approve.copy(expectedFinish = again.finish), finish + 13, false)
        renewedAgain.permits(finish + 9, finish + 14, 0) shouldBe false
    }
})

class RideBoardExtensionApiTest : IntegrationSpec({
    test("extending the implicit four hours notifies muted riders but never extends GPS consent") {
        onPremiseTestApp { client ->
            val owner = UserStore.user1
            val rider = UserStore.user2
            val event = EventStore.event2Asso1User1.id
            val path = "/api/events/$event"
            suspend fun load(who: Pair<Int, String> = owner) =
                client.get("$path/group/board") { auth(who) }.body<RideBoard>()
            suspend fun edit(action: BoardChange, who: Pair<Int, String> = owner) =
                client.patch("$path/group/board") {
                    auth(who)
                    contentType(ContentType.Application.Json)
                    setBody(action)
                }
            fun permits(user: Int, fix: Long, now: Long) = transaction {
                (connection.connection as Connection).maySharePosition(
                    event, user, Instant.fromEpochMilliseconds(fix), Instant.fromEpochMilliseconds(now),
                )
            }
            load()
            transaction {
                exec("UPDATE events SET start_date_time=now()-interval '3 hours',end_date_time=NULL WHERE id_event=$event")
            }
            val initial = edit(BoardChange("mute", value = true), rider).body<RideBoard>()
            val finish = initial.finish
            finish shouldBe initial.group.start + 14_400_000L
            val extend = BoardChange("extend", minutes = 30, expectedFinish = finish)
            edit(extend, rider).status shouldBe HttpStatusCode.Forbidden
            edit(extend.copy(minutes = 15)).status shouldBe HttpStatusCode.BadRequest
            val status = coroutineScope { List(2) { async { edit(extend).status } }.awaitAll() }
            status.toSet() shouldBe setOf(HttpStatusCode.OK, HttpStatusCode.Conflict)
            val later = load(rider)
            later.finish shouldBe finish + 1_800_000L
            client.get("$path/group") { auth(rider) }.body<RideGroup>().apply {
                this.finish shouldBe later.finish
                originalFinish shouldBe initial.finish
                sharingUntil shouldBe initial.finish
            }
            later.originalFinish shouldBe finish
            later.sharingUntil shouldBe finish
            later.muted shouldBe true
            transaction {
                exec("""SELECT "user" FROM notifications WHERE data LIKE '%extension%' ORDER BY id_notification""") { rows ->
                    buildList { while (rows.next()) add(rows.getInt(1)) }
                }
            } shouldBe listOf(rider.id)
            permits(rider.id, finish - 1, finish - 1) shouldBe true
            permits(rider.id, finish - 1, finish) shouldBe false
            val agree = BoardChange("allowExtra", expectedFinish = later.finish, value = true)
            edit(agree, rider).body<RideBoard>().sharingUntil shouldBe later.finish
            client.get("$path/group") { auth(rider) }.body<RideGroup>().sharingUntil shouldBe later.finish
            client.get("$path/group") { auth(owner) }.body<RideGroup>().sharingUntil shouldBe finish
            permits(rider.id, finish, finish + 1) shouldBe true
            permits(owner.id, finish, finish + 1) shouldBe false
            permits(UserStore.admin1.id, finish - 1, finish - 1) shouldBe false
            edit(agree.copy(value = false), rider).body<RideBoard>().sharingUntil shouldBe finish
            permits(rider.id, finish, finish + 1) shouldBe false
            edit(agree, rider).status shouldBe HttpStatusCode.OK
            edit(extend.copy(expectedFinish = later.finish)).body<RideBoard>().finish shouldBe finish + 3_600_000L
            load(rider).sharingUntil shouldBe later.finish
            edit(agree, rider).status shouldBe HttpStatusCode.Conflict
            client.patch("$path/finish") { auth(owner) }.status shouldBe HttpStatusCode.OK
            permits(rider.id, finish - 1, finish - 1) shouldBe false
            transaction {
                exec("""SELECT count(*) FROM event_ride_members WHERE extra_until IS NOT NULL""") {
                    it.next()
                    it.getInt(1)
                }
            } shouldBe 0
        }
    }
})
