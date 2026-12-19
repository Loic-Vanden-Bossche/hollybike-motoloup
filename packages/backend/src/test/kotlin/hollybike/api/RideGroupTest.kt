package hollybike.api

import hollybike.api.services.group.*
import hollybike.api.types.event.EEventStatus
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import kotlinx.serialization.json.Json

class RideGroupTest : FunSpec({
    val members = (1..5).map { RideMember(it, "Rider $it", it == 1, "main", "rider", null, "pending", null, null, null) }
    val base = RideGroup(1, EEventStatus.Scheduled, 120000, 100000, members)
    fun assign(id: Int, duty: String = "rider", pace: String = "easy", pilot: Int? = null, replace: Int? = null) =
        GroupChange("assign", id, pace, duty, pilot, replace)

    test("organizers can transfer riding duties without granting organizer privileges") {
        val lead = base.change(assign(2, "lead"))
        shouldThrow<GroupDenied> { lead.copy(self = 2).change(assign(1, "sweep")) }
        shouldThrow<GroupConflict> { lead.change(assign(3, "lead")) }
        val both = lead.change(assign(4, "lead", "steady")).change(assign(3, "lead", replace = 2))
        both.members.map { it.duty } shouldBe listOf("rider", "rider", "lead", "lead", "rider")
        both.members.filter { it.organizer }.map { it.id } shouldBe listOf(1)
        shouldThrow<GroupConflict> { both.change(assign(2, "lead", replace = 4)) }
        shouldThrow<GroupConflict> { both.change(assign(77)) }
    }

    test("one passenger follows the pilot's group and cannot lead, drive or form cycles") {
        val pair = base.change(assign(2, "sweep")).change(assign(3, pilot = 2))
        shouldThrow<GroupConflict> { pair.change(assign(4, pilot = 2)) }
        shouldThrow<GroupConflict> { pair.change(assign(4, pilot = 3)) }
        shouldThrow<GroupConflict> { pair.change(assign(2, pilot = 4)) }
        shouldThrow<IllegalArgumentException> { pair.change(assign(3, "lead", pilot = 2)) }
        shouldThrow<IllegalArgumentException> { pair.change(assign(2, pilot = 2)) }
        val moved = pair.change(assign(2, "lead", "brisk"))
        moved.members[2].pace shouldBe "brisk"
        moved.change(assign(3)).members[2].pilot shouldBe null
    }

    test("attendance separates a declared delay from an unconfirmed rider") {
        val late = GroupChange("attendance", value = "late", minutes = 15)
        val delayed = base.copy(self = 2).change(late)
        delayed.members[1].arrival shouldBe 1020000L
        delayed.members[2].attendance shouldBe "pending"
        shouldThrow<GroupDenied> { delayed.change(GroupChange("attendance", 1, value = "here")) }
        shouldThrow<GroupDenied> { base.change(late.copy(target = 2)) }
        shouldThrow<IllegalArgumentException> { base.change(late.copy(minutes = -1)) }
        delayed.copy(self = 1).change(GroupChange("attendance", 2, value = "here")).members[1].arrival shouldBe null
    }

    test("only the rider can signal during a live ride, clear the message or replace it") {
        val cmd = GroupChange("signal", value = "fuel")
        shouldThrow<GroupDenied> { base.change(cmd) }
        val live = base.copy(phase = EEventStatus.Now, now = 150000L)
        shouldThrow<GroupDenied> { live.change(cmd.copy(target = 2)) }
        shouldThrow<IllegalArgumentException> { live.change(cmd.copy(value = "invalid")) }
        for (signal in listOf("ok", "pause", "fuel", "mechanical", "meet")) {
            val current = live.change(cmd.copy(value = signal))
            current.members.first().reported shouldBe live.now
            current.members.first().signal shouldBe signal
            current.change(cmd.copy(value = "clear")).members shouldBe base.members
        }
        live.change(GroupChange("attendance", value = "late", minutes = 5)).members.first().arrival shouldBe 450000L
        Json.decodeFromString<RideGroup>(Json.encodeToString(live)) shouldBe live
        shouldThrow<GroupDenied> { live.copy(phase = EEventStatus.Finished).change(assign(3)) }
    }
})
