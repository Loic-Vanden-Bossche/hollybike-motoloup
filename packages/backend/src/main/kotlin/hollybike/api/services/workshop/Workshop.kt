package hollybike.api.services.workshop

import hollybike.api.types.event.EEventStatus
import kotlinx.serialization.EncodeDefault
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.Serializable

@Serializable
internal data class WorkshopChange(
    val action: String,
    val step: Int? = null,
    val id: Int? = null,
    val version: Int? = null,
    val base: String? = null,
    val member: Int? = null,
    val journey: Int? = null,
    val pauses: List<Int>? = null,
    val text: String = "",
    val km: Double? = null,
    val kind: String? = null,
    val activity: String? = null,
    val point: List<Double>? = null,
    val observed: Long? = null,
    val media: String? = null,
    val payload: String? = null,
    val revision: Int? = null,
    val resolved: Boolean? = null,
    val clientId: String? = null,
    val groups: List<TrialGroup>? = null,
    val start: Long? = null,
    val useBudget: Boolean = false,
    val usePauses: Boolean = false,
    val useDuration: Boolean = false,
) {
    fun body(optional: Boolean = false): String = text.trim().also {
        require((optional || it.isNotEmpty()) && it.length <= 600 && it.none { c -> c.isISOControl() && c != '\n' && c != '\r' })
    }
}

@Serializable
internal data class Workshop(
    val event: Int, val name: String, val self: Int, val manager: Boolean, val phase: EEventStatus,
    val start: Long, val end: Long?, val members: List<Volunteer>, val steps: List<Portion>,
    val notes: List<FieldNote>, val report: Report?, val draft: Int?,
)

@Serializable
internal data class Volunteer(val id: Int, val name: String)

@Serializable
internal data class Portion(
    val id: Int, val name: String, val activity: String, val base: String, val version: Int,
    val assignee: Int?, val reviewers: List<Int>, val reviewerName: String?,
    val affected: Int, val groups: List<String>, val current: Variant,
    val proposals: List<Proposal>, val history: List<Edition>, val comments: List<WorkshopComment>,
)

internal typealias Lines = List<List<List<Double>>>

@OptIn(ExperimentalSerializationApi::class)
@Serializable
internal data class Variant(
    val journey: Int, val name: String, val meters: Int?, val minutes: Int?, val pauses: List<Int>, val lines: Lines,
    @EncodeDefault val stops: List<WorkshopStop> = emptyList(),
)

@Serializable
internal data class WorkshopStop(val name: String, val point: List<Double>, val pause: Int)

@Serializable
internal data class Proposal(
    val id: Int, val author: String, val at: Long, val text: String, val base: String,
    val state: String, val route: Variant,
)

@Serializable
internal data class Edition(val version: Int, val at: Long, val route: Variant)

@Serializable
internal data class WorkshopComment(val author: String, val at: Long, val text: String, val km: Double?)

@Serializable
internal data class FieldNote(
    val id: Int, val step: Int?, val kind: String, val activity: String, val author: String,
    val source: String, val at: Long, val expires: Long, val resolved: Boolean, val text: String,
    val point: List<Double>?, val media: String?, val revision: Int,
)

@OptIn(ExperimentalSerializationApi::class)
@Serializable
internal data class TrialGroup(
    val name: String, val offset: Int, val speed: Int, val autonomy: Int, val extraPause: Int,
    @EncodeDefault val legs: List<TrialLeg> = emptyList(),
    val branch: Int? = null,
)

@Serializable
internal data class TrialLeg(
    val step: Int, val start: Long, val end: Long?, val pause: Int, val warning: String?,
)

@Serializable
internal data class Simulation(val groups: List<TrialGroup>)

@Serializable
internal data class Report(
    val covered: Int, val total: Int, val budget: Int?, val spent: Long, val steps: List<Measurement>,
)

@Serializable
internal data class Measurement(
    val step: Int, val meters: Int?, val minutes: Int?, val pause: Int?, val count: Int,
    val lines: Lines, val start: Long?, val end: Long?,
)
