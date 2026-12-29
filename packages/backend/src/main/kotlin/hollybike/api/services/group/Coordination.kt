package hollybike.api.services.group

import kotlinx.serialization.Serializable

// Times are UTC milliseconds, ids are stable across renames and reordering.
// Clients only submit references to routes already attached to this event.
@Serializable
internal data class CoordinationChange(
    val version: Int,
    val action: String,
    val id: Int? = null,
    val branch: Int? = null,
    val name: String? = null,
    val kind: String? = null,
    val step: Int? = null,
    val pace: String? = null,
    val depart: Long? = null,
    val meeting: String? = null,
    val at: Long? = null,
    val lead: Int? = null,
    val sweep: Int? = null,
    val members: List<Int> = emptyList(),
    val order: Int? = null,
    val commonStep: Int? = null,
    val volunteer: Int? = null,
    val state: String? = null,
    val text: String? = null,
    val from: Long? = null,
    val until: Long? = null,
    val target: Int? = null,
    val to: Int? = null,
    val companion: Int? = null,
    val value: Boolean? = null,
)

@Serializable
internal data class RideBranch(
    val id: Int, val order: Int, val name: String, val kind: String, val step: Int, val activity: String,
    val pace: String, val depart: Long, val meeting: String, val at: Long, val lead: Int, val sweep: Int?,
    val members: List<Int>, val closed: String?, val ready: String, val reason: String?, val updated: Long?,
    val from: Long?, val until: Long?, val source: String?, val meters: Int?, val climb: Int?, val effort: String?,
)

@Serializable
internal data class CoordinationRequest(
    val id: Int, val kind: String, val branch: Int, val to: Int?, val members: List<Int>, val pending: List<Int>,
    val text: String?, val until: Long?, val meeting: String?,
)

@Serializable
internal data class CoordinationMark(val member: Int, val branch: Int, val state: String, val at: Long)

@Serializable
internal data class MealSummary(
    val activity: String, val people: Int, val vehicles: Int, val late: Int, val from: Long?, val until: Long?,
)

@Serializable
internal data class Coordination(
    val version: Int, val branches: List<RideBranch>, val requests: List<CoordinationRequest>,
    val marks: List<CoordinationMark>, val meeting: String?, val at: Long?, val commonStep: Int?,
    val volunteer: Int?, val meal: List<MealSummary>, val mealOnly: Boolean, val briefing: String, val updated: Long,
)

// Persist only the coordination state, never positions, assistance details,
// generated summaries, member names or a copy of the GPX.
@Serializable
internal data class CoordinationState(
    val version: Int = 0, val updated: Long = 0,
    val branches: List<RideBranch> = emptyList(),
    val requests: List<CoordinationRequest> = emptyList(),
    val marks: List<CoordinationMark> = emptyList(),
    val meeting: String? = null, val at: Long? = null, val commonStep: Int? = null, val volunteer: Int? = null,
    val meetingUpdated: Long = 0,
    val checks: Map<Int, DepartureCheck> = emptyMap(),
)

internal fun CoordinationState.activeLead(b: RideBranch, now: Long) =
    requests.find {
        it.kind == "relay" && it.branch == b.id && it.pending.isEmpty() && (it.until ?: 0L) > now
    }?.members?.single() ?: b.lead

@Serializable
internal data class DepartureCheck(
    val members: List<Int>, val vehicles: List<Int>, val route: String, val stop: Int?, val marks: Map<Int, String>,
)

internal data class CoordinationStep(
    val id: Int, val activity: String, val meters: Int?, val climb: Int?, val effort: String?, val revision: String,
)
