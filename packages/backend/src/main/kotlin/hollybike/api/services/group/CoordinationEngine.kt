package hollybike.api.services.group

import hollybike.api.types.event.EEventStatus

private const val DAY = 86_400_000L

private fun String?.label() = requireNotNull(this).trim().also {
    require(it.length in 1..120 && it.none(Char::isISOControl))
}

private fun allow(condition: Boolean) {
    if (!condition) throw GroupDenied()
}

private fun current(condition: Boolean) {
    if (!condition) throw GroupConflict()
}

internal class CoordinationEngine(
    private val group: RideGroup,
    private val steps: Map<Int, CoordinationStep>,
    private val stop: RideStop?,
    stored: CoordinationState,
) {
    private val self = group.self
    private val now = group.now
    private val riders = group.members.associateBy { it.id }
    private val organizer = riders.getValue(self).organizer
    private val end = group.finish ?: (group.start + 4 * 3_600_000L)
    private val nextId get() = state.version + 1
    val notify = mutableSetOf<Int>()

    // Expiration is checked on every read and before every write. It never
    // relies on a client closing the screen or on a scheduled cleanup task.
    var state = stored.copy(
        branches = stored.branches.map { branch ->
            val route = steps[branch.step]
            branch.copy(
                members = branch.members.filter { it in riders },
                lead = branch.lead.takeIf { it in riders } ?: 0,
                sweep = branch.sweep?.takeIf { it in riders },
                closed = if (route?.activity == branch.activity) branch.closed else "Tracé à revoir",
                meters = route?.meters, climb = route?.climb, effort = route?.effort,
            )
        },
        requests = stored.requests.filter { request ->
            (request.until == null || request.until > now) && request.members.all { it in riders }
        },
        marks = stored.marks.filter { it.member in riders },
        volunteer = stored.volunteer?.takeIf { it in riders },
        commonStep = stored.commonStep?.takeIf { it in steps },
    )
        private set

    private fun branch(id: Int?) = state.branches.firstOrNull { it.id == id } ?: throw GroupConflict()
    private fun assigned(member: Int) = state.branches.firstOrNull { member in it.members }
    private fun lead(branch: RideBranch) = state.activeLead(branch, now)
    private fun manages(branch: RideBranch) = organizer || self == lead(branch) || self == branch.sweep
    private fun crew(member: Int): List<Int> {
        val rider = riders[member] ?: throw GroupConflict()
        val driver = rider.pilot ?: member
        return listOfNotNull(driver, group.members.firstOrNull { it.pilot == driver }?.id)
    }

    private fun time(value: Long?) = requireNotNull(value).also {
        require(it in group.start - DAY..end + DAY)
    }

    private fun update(branch: RideBranch) {
        state = state.copy(branches = state.branches.map { if (it.id == branch.id) branch else it })
    }

    private fun review(branch: RideBranch, reason: String) = when (branch.ready) {
        "pending" -> branch
        else -> branch.copy(ready = "review", reason = reason, updated = now)
    }

    private fun activeStop(branch: RideBranch) = stop?.takeIf {
        !it.closed && (it.step == null || it.step == branch.step || it.step == state.commonStep)
    }

    private fun marks(branch: RideBranch): List<CoordinationMark> {
        val pause = activeStop(branch)
        val detached = state.requests.filter { it.branch == branch.id && it.kind == "detach" }
            .flatMap { it.members }.toSet()
        val received = state.marks.filter { it.branch == branch.id && (pause == null || it.at >= pause.at) }
            .associateBy { it.member }
        val call = pause?.marks?.associateBy { it.member }
        return branch.members.mapNotNull { id ->
            if (id in detached) return@mapNotNull null
            val mark = call?.get(id)
            when (mark?.state) {
                "here", "left" -> CoordinationMark(id, branch.id, mark.state, mark.recordedAt ?: received[id]?.at ?: pause.at)
                "pending" -> null
                else -> received[id]
            }
        }
    }

    private fun check(branch: RideBranch) = DepartureCheck(
        branch.members.sorted(), branch.members.filter { riders.getValue(it).pilot == null }.sorted(),
        steps[branch.step]?.revision.orEmpty(), activeStop(branch)?.id,
        marks(branch).associate { it.member to it.state },
    )

    private fun status(branch: RideBranch): RideBranch {
        if (branch.ready !in setOf("ready", "go")) return branch
        val before = state.checks[branch.id] ?: return review(branch, "Vérification manquante")
        val after = check(branch)
        if (before == after) return branch
        val delta = after.members.size - before.members.size
        val arrivals = after.marks.count { it.value == "here" && before.marks[it.key] != "here" }
        val reason = when {
            delta > 0 -> "$delta arrivée" + if (delta > 1) "s" else ""
            delta < 0 -> "${-delta} départ" + if (delta < -1) "s" else ""
            after.route != before.route -> "Tracé modifié"
            after.stop != before.stop -> "Nouveau regroupement"
            arrivals > 0 -> "$arrivals arrivée" + if (arrivals > 1) "s" else ""
            else -> "Effectif modifié"
        }
        return review(branch, reason)
    }

    fun apply(change: CoordinationChange) {
        current(change.version == state.version)
        if (change.action !in setOf("branch", "close", "meeting", "choose", "eta")) {
            allow(group.phase == EEventStatus.Now)
        }
        state = state.copy(branches = state.branches.map(::status))
        when (change.action) {
            "branch" -> saveBranch(change)
            "meeting" -> meeting(change)
            "answer", "rejoin", "endRelay" -> resolve(change)
            else -> {
                val b = branch(change.branch)
                if (change.action !in setOf("close", "transfer", "mark")) current(b.closed == null)
                when (change.action) {
                    "close" -> {
                        allow(organizer)
                        val reason = change.text?.takeUnless { it.isBlank() }?.label()
                        if (reason == null) current(steps[b.step]?.activity == b.activity)
                        update(review(b.copy(closed = reason), "Accès modifié"))
                        notify.addAll(b.members)
                    }
                    "choose" -> choose(b)
                    "mark" -> mark(b, change)
                    "eta" -> {
                        allow(manages(b))
                        val from = time(change.from)
                        val until = time(change.until)
                        require(from <= until)
                        update(b.copy(from = from, until = until, source = "Heure déclarée"))
                    }
                    "ready", "go" -> signal(b, change)
                    "transfer", "relay", "detach" -> propose(b, change)
                    else -> throw IllegalArgumentException()
                }
            }
        }
        state = state.copy(version = nextId, updated = now)
    }

    private fun saveBranch(c: CoordinationChange) {
        allow(organizer)
        val previous = c.id?.let(::branch)
        require(c.kind in setOf("approach", "short", "long", "summit"))
        require(c.pace in setOf("main", "easy", "steady", "brisk"))
        val step = steps[c.step] ?: throw GroupConflict()
        val depart = time(c.depart)
        val at = time(c.at)
        require(at > depart && c.lead != c.sweep)
        val lead = requireNotNull(c.lead)
        val leaders = listOfNotNull(lead, c.sweep)
        require(leaders.all { it in riders && riders.getValue(it).pilot == null })
        val members = (c.members + leaders).flatMap(::crew).distinct()
        if (step.activity != "moto") require(members.none { riders.getValue(it).pilot != null })
        if (step.activity == "moto") require(c.kind != "summit")
        current(state.branches.none { b -> b.id != c.id && b.members.any { it in members } })
        if (previous != null) {
            current(state.requests.none { it.branch == previous.id || it.to == previous.id })
            if (group.phase == EEventStatus.Now) {
                current(previous.members.all { it in members })
            }
        }
        val siblings = state.branches.filter { it.id != c.id }.toMutableList()
        require(siblings.size < 40)
        val order = (c.order ?: previous?.order ?: siblings.size).coerceIn(0, siblings.size)
        val item = RideBranch(
            c.id ?: nextId, order, c.name.label(), requireNotNull(c.kind), step.id, step.activity,
            requireNotNull(c.pace), depart, c.meeting.label(), at, lead, c.sweep, members,
            previous?.closed, "pending", null, now, null, null, null, step.meters, step.climb, step.effort,
        )
        val changed = when {
            previous == null -> item
            previous.kind == item.kind && previous.step == item.step && previous.activity == item.activity &&
                previous.pace == item.pace && previous.depart == item.depart && previous.at == item.at &&
                previous.meeting == item.meeting && previous.lead == item.lead && previous.sweep == item.sweep &&
                previous.members.toSet() == item.members.toSet() -> previous.copy(name = item.name, order = order)
            previous.ready == "pending" -> item
            else -> item.copy(ready = "review", reason = "Départ modifié")
        }
        siblings.add(order, changed)
        state = state.copy(
            branches = siblings.mapIndexed { i, b -> b.copy(order = i) },
            marks = state.marks.filter { it.branch != c.id || it.member in members && previous?.step == item.step },
        )
        notify.addAll(members)
        previous?.let { notify.addAll(it.members) }
    }

    private fun meeting(c: CoordinationChange) {
        allow(organizer)
        if (c.commonStep != null) current(c.commonStep in steps)
        if (c.volunteer != null) current(c.volunteer in riders)
        state = state.copy(
            meeting = c.meeting.label(), at = time(c.at), commonStep = c.commonStep,
            volunteer = c.volunteer, meetingUpdated = now,
            branches = state.branches.map { review(it, "Rendez-vous modifié") },
        )
        notify.addAll(riders.keys)
    }

    private fun choose(destination: RideBranch) {
        val origin = assigned(self)
        val people = crew(self)
        allow(self == people.first())
        current(state.requests.none { r -> r.members.any { it in people } })
        if (origin != null) {
            current(origin.id != destination.id)
            allow(origin.kind in setOf("short", "long") && destination.kind in setOf("short", "long"))
            // A linked passenger must consent to a transfer.
            allow(people.size == 1)
        }
        move(people, origin, destination)
    }

    private fun move(people: List<Int>, origin: RideBranch?, destination: RideBranch) {
        current(destination.closed == null && (destination.activity == "moto" || people.size == 1))
        if (origin != null) {
            current(origin.lead !in people && origin.sweep !in people && lead(origin) !in people)
            current(people.all { it in origin.members })
            current((origin.activity == "moto") == (destination.activity == "moto"))
            update(origin.copy(members = origin.members - people.toSet()))
            notify.addAll(listOfNotNull(lead(origin), origin.sweep))
        }
        current(people.all { assigned(it) == null })
        update(destination.copy(members = destination.members + people))
        state = state.copy(marks = state.marks.filter { it.member !in people })
        notify.addAll(listOfNotNull(lead(destination), destination.sweep) + people)
    }

    private fun mark(b: RideBranch, c: CoordinationChange) {
        allow(self in b.members)
        current(state.requests.none { it.kind == "detach" && self in it.members })
        val status = requireNotNull(c.state)
        require(status in setOf("here", "left", "pause"))
        state = state.copy(
            marks = state.marks.filter { it.member != self } + CoordinationMark(self, b.id, status, now),
        )
        notify.addAll(listOfNotNull(lead(b), b.sweep))
    }

    private fun signal(b: RideBranch, c: CoordinationChange) {
        val go = c.action == "go"
        val status = if (go) "go" else requireNotNull(c.state)
        if (go) {
            allow(self == lead(b))
            current(b.ready == "ready")
        } else {
            allow(self == b.sweep || b.sweep == null && organizer)
            require(status in setOf("ready", "blocked"))
        }
        if (status != "blocked") {
            current(state.requests.none { it.kind == "detach" && it.branch == b.id })
        }
        val reason = if (status == "blocked") c.text.label() else null
        state = state.copy(checks = state.checks + (b.id to check(b)))
        update(b.copy(ready = status, reason = reason, updated = now))
        notify.addAll(if (go) b.members else listOf(lead(b)))
    }

    private fun propose(b: RideBranch, c: CoordinationChange) {
        allow(manages(b))
        val target = requireNotNull(c.target)
        current(target in b.members)
        val members: List<Int>
        val pending: List<Int>
        var until: Long? = null
        var to: Int? = null
        var text: String? = null
        var meeting: String? = null
        when (c.action) {
            "transfer" -> {
                val dest = branch(c.to)
                current(dest.id != b.id && dest.closed == null && lead(dest) != 0)
                current((b.activity == "moto") == (dest.activity == "moto"))
                members = crew(target)
                current(b.lead !in members && b.sweep !in members && lead(b) !in members)
                pending = (members + lead(dest)).distinct()
                to = dest.id
            }
            "relay" -> {
                allow(organizer || self == lead(b))
                current(state.requests.none { it.branch == b.id && it.kind == "relay" })
                require(target != b.lead && target != b.sweep && riders.getValue(target).pilot == null)
                until = requireNotNull(c.until)
                require(until in now + 1..end)
                members = listOf(target)
                pending = members
            }
            else -> {
                val companion = requireNotNull(c.companion)
                current(companion in b.members && companion != target)
                members = (crew(target) + crew(companion)).distinct()
                text = c.text.label()
                meeting = c.meeting.label()
                pending = emptyList()
                update(review(b, "Détachement en cours"))
            }
        }
        current(members.all { it in b.members })
        current(state.requests.none { r -> r.members.any { it in members } })
        val request = CoordinationRequest(nextId, c.action, b.id, to, members, pending, text, until, meeting)
        state = state.copy(requests = state.requests + request)
        notify.addAll(members + pending + lead(b))
    }

    private fun resolve(c: CoordinationChange) {
        val r = state.requests.firstOrNull { it.id == c.id } ?: throw GroupConflict()
        val b = branch(r.branch)
        val remaining = state.requests - r
        when (c.action) {
            "answer" -> {
                allow(self in r.pending)
                val approved = requireNotNull(c.value)
                val waiting = r.pending - self
                if (approved && waiting.isNotEmpty()) {
                    state = state.copy(requests = remaining + r.copy(pending = waiting))
                    return
                }
                if (approved) {
                    if (r.kind == "transfer") {
                        val dest = branch(r.to)
                        current(r.members == crew(r.members.first()) && lead(dest) != 0)
                        move(r.members, b, dest)
                    } else {
                        current(b.closed == null)
                        update(review(b, "Relève acceptée"))
                        state = state.copy(requests = remaining + r.copy(pending = emptyList()))
                        notify.addAll(b.members)
                        return
                    }
                }
            }
            "endRelay" -> {
                allow(organizer || self == b.lead || self == lead(b))
                current(r.kind == "relay")
                update(review(b, "Fin de la relève"))
            }
            "rejoin" -> {
                allow(manages(b))
                current(r.kind == "detach")
                update(review(b, "Retour du détachement"))
                state = state.copy(marks = state.marks.filter { it.member !in r.members } +
                    r.members.map { CoordinationMark(it, b.id, "here", now) })
            }
        }
        state = state.copy(requests = remaining)
        notify.addAll(r.members + b.lead + listOfNotNull(b.sweep))
    }

    private fun withWindow(branch: RideBranch): RideBranch {
        val b = status(branch).copy(lead = lead(branch))
        if (b.from != null) return b
        val declared = b.members.mapNotNull { riders.getValue(it).arrival }
        if (declared.isNotEmpty()) {
            return b.copy(from = declared.min(), until = declared.max(), source = "Heure déclarée")
        }
        val received = marks(b).filter { it.state == "here" }.map { it.at }
        if (received.isEmpty()) return b
        // At the meeting point these are observations, not a GPS-derived
        // prediction of where the people who have not answered might be.
        return b.copy(from = received.min(), until = received.max(), source = "Dernier pointage")
    }

    private fun meal(branches: List<RideBranch>): List<MealSummary> =
        branches.groupBy { it.activity }.map { (activity, items) ->
            val attending = items.flatMap { b ->
                val left = marks(b).filter { it.state == "left" }.map { it.member }.toSet()
                b.members.filter { it !in left }
            }.distinct()
            val delayed = items.filter { b ->
                val at = state.at ?: b.at
                b.from?.let { it > at } == true
            }.flatMap { it.members }.toSet()
            MealSummary(activity, attending.size, attending.count { riders.getValue(it).pilot == null },
                attending.count { it in delayed || riders.getValue(it).attendance == "late" },
                items.mapNotNull { it.from }.minOrNull(), items.mapNotNull { it.until }.maxOrNull())
        }

    fun view(briefing: String, briefingTime: Long): Coordination {
        val branches = state.branches.map(::withWindow)
        val mine = assigned(self)
        val mealOnly = !organizer && self == state.volunteer && mine == null
        val allowed = branches.filter { organizer || self in it.members }
        val visible = if (mealOnly) emptyList() else branches.map { b ->
            when {
                manages(b) -> b
                self in b.members -> b.copy(reason = null)
                else -> b.copy(lead = 0, sweep = null, members = emptyList(), ready = "pending",
                    reason = null, from = null, until = null, source = null, updated = null)
            }
        }
        val requests = if (mealOnly) emptyList() else state.requests.mapNotNull { r ->
            when {
                manages(branch(r.branch)) || self in r.members || self in r.pending ||
                    (r.to != null && manages(branch(r.to))) -> r
                r.kind == "detach" && r.branch == mine?.id -> r.copy(text = null)
                else -> null
            }
        }
        return Coordination(state.version, visible, requests, allowed.flatMap(::marks),
            state.meeting, state.at, state.commonStep, state.volunteer,
            if (organizer || self == state.volunteer) meal(branches) else emptyList(),
            mealOnly, if (mealOnly) "" else briefing, maxOf(state.updated, if (mealOnly) 0 else briefingTime))
    }
}
