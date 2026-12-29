package hollybike.api.services.workshop

import hollybike.api.services.group.GroupConflict
import hollybike.api.services.group.RideSession
import kotlin.math.ceil

internal fun paceLabel(code: String): String = when (code) {
    "easy" -> "Détente"
    "steady" -> "Régulier"
    "brisk" -> "Soutenu"
    else -> "Groupe principal"
}

private fun trial(name: String, activity: String, pace: String, offset: Int = 0): TrialGroup {
    val speed = speedFor(activity)
    val adjust = when (pace) {
        "easy" -> .8
        "brisk" -> 1.2
        else -> 1.0
    }
    return TrialGroup(name, offset.coerceIn(-1440, 1440), (speed * adjust).toInt(),
        if (activity == "moto") 200 else 45, 0)
}

/** A rehearsal is a pure projection. In particular it never calls the reminder or registration services. */
internal fun simulateDay(
    ride: RideSession, tracks: List<Pair<StepRef, WorkshopTrack?>>, groups: List<TrialGroup>?,
): Simulation {
    if (tracks.isEmpty()) throw GroupConflict()
    val branches = ride.coordination.branches.filter { it.closed == null }
    val start = ride.group.start
    val first = tracks.first().first.activity
    val defaults = if (branches.isNotEmpty()) {
        val names = mutableSetOf<String>()
        branches.map { b ->
            var name = b.name.take(100)
            var index = 2
            while (!names.add(name.lowercase())) name = "${b.name.take(92)} · ${index++}"
            trial(name, b.activity, b.pace, ((b.depart - start) / 60000).toInt()).copy(branch = b.id)
        }
    } else {
        ride.group.members.map { it.pace }.distinct().map { trial(paceLabel(it), first, it) }
    }
    val runs = groups ?: defaults
    require(runs.size in 1..40 && runs.distinctBy { it.name.lowercase() }.size == runs.size)
    val scheduled = runs.map { group ->
        require(group.name.isNotBlank() && group.name.length <= 100 && group.name.none(Char::isISOControl))
        require(group.speed in 4..140 && group.autonomy in 1..1500 && group.offset in -1440..1440 && group.extraPause in 0..240)
        val id = group.branch ?: defaults.find { it.name == group.name }?.branch
        val branch = id?.let { key -> branches.find { it.id == key } ?: throw GroupConflict() }
        var time = start + group.offset * 60000L
        var distance = 0L
        var known = true
        val legs = buildList {
            for ((ref, track) in tracks) {
                if (branch != null) {
                    if ((branch.activity == "moto") != (ref.activity == "moto")) continue
                    if (ride.coordination.branches.any { it.step == ref.step } &&
                        (branch.step != ref.step || branch.activity != ref.activity)) continue
                }
                val meters = track?.meters ?: ref.route.meters
                val planned = track?.summary(ref.route.id, ref.name, ref.activity, ref.pauses)?.pauses ?: ref.pauses.orEmpty()
                val pause = planned.sum() + group.extraPause
                val issues = mutableListOf<String>()
                val depart = time
                if (meters == null || !known) {
                    issues.add("Horaire non couvert")
                    known = false
                } else {
                    val supplies = track?.supplies(ref.activity).orEmpty()
                    var last = 0
                    var gap = distance
                    for (stop in supplies) {
                        gap = maxOf(gap, distance + stop - last)
                        last = stop
                        distance = 0
                    }
                    distance += meters - last
                    if (maxOf(gap, distance) > group.autonomy * 1000L) {
                        issues.add("Ravitaillement à vérifier sur ${ceil(maxOf(gap, distance) / 1000.0).toInt()} km")
                    }
                    time += (travelMinutes(meters, group.speed) + pause) * 60000L
                    val meeting = branch?.takeIf { it.step == ref.step }?.at
                        ?: ride.coordination.takeIf { it.commonStep == ref.step }?.at
                    if (meeting != null && time > meeting) issues.add("Rendez-vous manqué de ${(time - meeting + 59999) / 60000} min")
                    if (time > ride.end) issues.add("Fin prévue dépassée")
                }
                add(TrialLeg(ref.step, depart, time.takeIf { known }, pause, issues.joinToString(" · ").ifEmpty { null }))
            }
        }
        group.copy(legs = legs, branch = id)
    }
    val firstArrival = scheduled.flatMap { it.legs }.groupBy { it.step }.mapValues { (_, rows) ->
        rows.mapNotNull { it.end }.minOrNull()
    }
    return Simulation(scheduled.map { run ->
        run.copy(legs = run.legs.map { leg ->
            val earliest = firstArrival[leg.step]
            if (leg.end == null || earliest == null || leg.end <= earliest + 900000L) leg
            else leg.copy(warning = listOfNotNull(leg.warning, "Regroupement décalé de ${(leg.end - earliest) / 60000} min")
                .joinToString(" · "))
        })
    })
}
