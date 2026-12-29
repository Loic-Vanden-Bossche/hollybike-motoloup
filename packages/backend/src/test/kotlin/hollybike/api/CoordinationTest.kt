package hollybike.api

import hollybike.api.services.group.*
import hollybike.api.types.event.EEventStatus
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe

class CoordinationTest : FunSpec({
    val members = (1..23).map {
        RideMember(it, "Membre $it", it == 1, "easy", "rider",
            when (it) { 5, 7, 9 -> it - 1; else -> null }, "pending", null, null, null)
    }
    val group = RideGroup(1, EEventStatus.Now, 1000, 10_000, members, 90_000)
    val steps = (1..5).associateWith {
        CoordinationStep(it, if (it < 3) "moto" else "gravel", 12000, 300, "moderate", "original")
    }
    fun engine(state: CoordinationState, user: Int = 1, now: Long = group.now) =
        CoordinationEngine(group.copy(self = user, now = now), steps, null, state)
    fun act(state: CoordinationState, user: Int, command: CoordinationChange) =
        engine(state, user).apply { apply(command.copy(version = state.version)) }.state

    val a = CoordinationChange(0, "branch", name = "Grenoble", kind = "approach", step = 1, pace = "easy",
        depart = 3000, meeting = "Lac", at = 30000, lead = 2, sweep = 3, members = listOf(4, 6, 8, 10))
    val b = a.copy(name = "Chambéry", step = 2, lead = 11, sweep = 12, members = (13..23).toList() + 1)
    val one = act(CoordinationState(), 1, a)
    val two = act(one, 1, b)
    val ready = CoordinationChange(0, "ready", branch = 1, state = "ready")

    test("two branches of one pace keep their ids and do not reveal the other group's status") {
        val edited = act(two, 1, b.copy(id = 2, name = "Chambéry B", order = 0))
        edited.branches.map { it.id } shouldBe listOf(2, 1)
        val seen = engine(edited, 5).view("", 0)
        seen.branches.first().members shouldBe emptyList()
        seen.branches.last().members.size shouldBe 9
        shouldThrow<GroupDenied> { act(two, 2, ready) }
        shouldThrow<GroupDenied> { act(two, 11, ready) }
        shouldThrow<GroupConflict> { engine(two, 3).apply(ready.copy(version = 1)) }
        shouldThrow<GroupConflict> { act(two, 2, CoordinationChange(0, "go", branch = 1)) }
        val checked = act(two, 3, ready)
        act(checked, 2, CoordinationChange(0, "go", branch = 1)).branches.first().ready shouldBe "go"
        val revision = steps + (1 to steps.getValue(1).copy(revision = "Plan B 2"))
        val changed = CoordinationEngine(group, revision, null, checked)
        changed.view("", 0).branches.first().ready shouldBe "review"
        shouldThrow<GroupConflict> {
            CoordinationEngine(group.copy(self = 2), revision, null, checked)
                .apply(CoordinationChange(checked.version, "go", branch = 1))
        }
    }

    test("transfers require both members and the receiving leader, preserving 23 people on 20 bikes") {
        val checked = act(act(two, 3, ready), 12, ready.copy(branch = 2))
        val transfer = CoordinationChange(0, "transfer", branch = 1, to = 2, target = 5)
        val proposed = act(checked, 2, transfer)
        shouldThrow<GroupConflict> { act(proposed, 3, transfer) }
        val request = proposed.requests.single()
        request.pending shouldBe listOf(4, 5, 11)
        val approval = CoordinationChange(0, "answer", id = request.id, value = true)
        shouldThrow<GroupDenied> { act(proposed, 1, approval) }
        val partial = act(act(proposed, 4, approval), 11, approval)
        partial.branches shouldBe checked.branches
        val moved = act(partial, 5, approval)
        val result = engine(moved).view("", 0)
        result.branches.flatMap { it.members }.distinct().size shouldBe 23
        result.branches.last().members.takeLast(2) shouldBe listOf(4, 5)
        result.meal.single().people shouldBe 23
        result.meal.single().vehicles shouldBe 20
        result.branches.map { it.ready } shouldBe listOf("review", "review")
        shouldThrow<GroupConflict> { act(moved, 2, transfer) }
    }

    test("riders and cyclists meet once without receiving each other's plan or locations") {
        val extras = listOf(24, 25, 26).map { members.last().copy(id = it) }
        val mixed = group.copy(members = members + extras)
        val day = CoordinationEngine(mixed, steps, null, two)
        day.apply(a.copy(version = 2, kind = "short", step = 3, name = "Boucle vélo",
            lead = 24, sweep = 25, members = emptyList()))
        day.apply(CoordinationChange(3, "meeting", meeting = "Déjeuner", at = 60_000, volunteer = 26))
        val view = CoordinationEngine(mixed.copy(self = 26), steps, null, day.state).view("Information privée", 0)
        view.briefing shouldBe ""
        view.branches shouldBe emptyList()
        view.meal.associate { it.activity to (it.people to it.vehicles) } shouldBe mapOf(
            "moto" to (23 to 20), "gravel" to (2 to 2),
        )
        val session = RideSession(1, mixed.copy(self = 24), mixed.members.associate { it.id to it.id },
            emptySet(), RideTiming(1000, 90000, 90000), day.state)
        session.allowedStep(session.caller, 1, "moto") shouldBe false
        session.allowedStep(session.caller, 4, "moto") shouldBe false
        session.allowedStep(session.caller, 3, "gravel") shouldBe true
        session.allowedStep(members[1], 2, "moto") shouldBe false
        session.allowedStep(members[1], 1, "moto") shouldBe true
        val past = RideIncident(7, 2, "flat", "", "easy", 1, 1, null, "open", 45.0, 5.0, 90_000L,
            audience = setOf(2, 4, 5))
        past.visibleTo(members[3].copy(pace = "main")) shouldBe true
        past.visibleTo(members[10]) shouldBe false
    }

    test("replacement accepts first, only guides that branch and loses temporary rights on expiry") {
        val request = act(two, 2, CoordinationChange(0, "relay", branch = 1, target = 10, until = 20000))
        val accept = CoordinationChange(0, "answer", id = request.requests.single().id, value = true)
        engine(request).view("", 0).branches.first().lead shouldBe 2
        act(request, 10, accept.copy(value = false)).requests shouldBe emptyList()
        val active = act(request, 10, accept)
        engine(active).view("", 0).branches.first().lead shouldBe 10
        val eta = CoordinationChange(0, "eta", branch = 1, from = 12000, until = 20000)
        shouldThrow<GroupDenied> { act(active, 10, eta.copy(branch = 2)) }
        shouldThrow<GroupDenied> { act(active, 2, eta) }
        act(active, 10, eta).branches.first().from shouldBe 12000L
        val after = engine(active, 10, 20000)
        after.view("", 0).branches.first().lead shouldBe 2
        shouldThrow<GroupDenied> { after.apply(eta.copy(version = active.version)) }
    }

    test("the return of a breakaway must be explicitly confirmed, never inferred from an incident") {
        val out = act(two, 2, CoordinationChange(0, "detach", branch = 1, target = 4,
            companion = 10, text = "Panne", meeting = "Station"))
        engine(out, 8).view("", 0).requests.single().text shouldBe null
        engine(out, 11).view("", 0).requests shouldBe emptyList()
        shouldThrow<GroupConflict> { act(out, 3, ready) }
        val command = CoordinationChange(0, "rejoin", id = out.requests.single().id)
        shouldThrow<GroupDenied> { act(out, 10, command) }
        val back = act(out, 3, command)
        back.requests shouldBe emptyList()
        back.marks.map { it.member } shouldBe listOf(4, 5, 10)
    }

    test("same-practice loop change, closure and attendance without sharing a location") {
        val short = a.copy(kind = "short", step = 3, lead = 2, sweep = null, members = listOf(10))
        val long = short.copy(kind = "long", step = 4, lead = 11, members = emptyList())
        val choices = act(act(CoordinationState(), 1, short), 1, long)
        val choose = CoordinationChange(0, "choose", branch = 2)
        val closed = act(choices, 1, CoordinationChange(0, "close", branch = 2, text = "Accès fermé"))
        shouldThrow<GroupConflict> { act(closed, 10, choose) }
        val selected = act(choices, 10, choose)
        selected.branches.first().members shouldBe listOf(2)
        selected.branches.last().members shouldBe listOf(11, 10)
        val mark = CoordinationChange(0, "mark", branch = 2, state = "here")
        shouldThrow<GroupDenied> { act(selected, 2, mark) }
        val here = act(selected, 10, mark)
        engine(here).view("", 0).branches.last().from shouldBe 10000L
        val left = act(here, 10, mark.copy(state = "left"))
        engine(left).view("", 0).meal.single().people shouldBe 2
    }
})
