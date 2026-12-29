package hollybike.api.services.voyage

import hollybike.api.types.event.EEventStatus
import kotlinx.serialization.Serializable

@Serializable
internal data class Service(
    val id: Int = 0, val day: Int, val name: String, val kind: String,
    val start: Long, val end: Long, val offset: Int, val endOffset: Int,
    val activity: String = "", val meters: Int = 0, val destination: String = "",
    val capacity: Int? = null, val deadline: Long? = null, val booking: String? = null,
    val step: Int? = null, val pause: Int = 0,
)

@Serializable
internal data class Choice(val from: Int, val to: Int, val services: List<Int>)

@Serializable
internal data class Gear(
    val id: Int = 0, val day: Int, val name: String, val bag: String = "", val quantity: Int,
    val grams: Int? = null, val personal: Boolean, val carrier: Int? = null, val carrierName: String? = null,
)

@Serializable
internal data class Need(val day: Int, val activity: String, val kind: String, val meters: Int)

@Serializable
internal data class Supply(
    val id: Int = 0, val day: Int, val activity: String, val kind: String,
    val name: String, val meters: Int, val checked: Long? = null, val backup: Boolean = false,
)

@Serializable
internal data class Gap(
    val day: Int, val activity: String, val kind: String, val total: Int, val longest: Int,
    val alternative: Int, val limit: Int?, val missing: Int,
)

@Serializable
internal data class Lodge(
    val id: Int = 0, val day: Int, val name: String, val cycle: Boolean? = null,
    val motor: Boolean? = null, val power: Boolean? = null, val late: Boolean? = null,
)

@Serializable
internal data class VoyageChange(
    val action: String, val revision: Int, val id: Int? = null, val service: Service? = null,
    val participation: Choice? = null, val expires: Long? = null, val gear: Gear? = null,
    val day: Int? = null, val target: Int? = null, val personal: Boolean? = null,
    val need: Need? = null, val supply: Supply? = null, val lodging: Lodge? = null,
    val step: Int? = null, val split: Split? = null, val limit: Long? = null,
    val margin: Int = 0, val date: String? = null,
)

@Serializable
internal data class Place(val member: Int, val state: String, val expires: Long? = null)

@Serializable
internal data class VoyagePlan(
    val next: Int = 1,
    val services: List<Service> = emptyList(),
    val choices: Map<Int, Choice> = emptyMap(),
    val seats: Map<Int, List<Place>> = emptyMap(),
    val gear: List<Gear> = emptyList(),
    val needs: Map<Int, List<Need>> = emptyMap(),
    val supplies: List<Supply> = emptyList(),
    val lodgings: List<Lodge> = emptyList(),
    val stages: List<Stage> = emptyList(),
    val source: String? = null,
    val joined: Map<Int, String> = emptyMap(),
    val lastEdit: Map<Int, Int> = emptyMap(),
    val programVersion: Int = 0,
)

@Serializable
internal data class BookingSummary(val kind: String, val name: String, val at: Long?, val confirmed: Boolean)

@Serializable
internal data class DaySummary(
    val id: Int, val date: String, val title: String, val start: Long, val finish: Long, val offset: Int,
    val endOffset: Int, val bookings: List<BookingSummary>, val members: Int, val totals: Map<String, Int>,
)

@Serializable
internal data class Attendee(val id: Int, val name: String, val state: String, val expires: Long?)

@Serializable
internal data class Slot(
    val id: Int, val day: Int, val name: String, val kind: String, val start: Long, val end: Long,
    val offset: Int, val endOffset: Int, val activity: String, val meters: Int, val destination: String,
    val capacity: Int?, val deadline: Long?, val booking: String?, val step: Int?, val pause: Int,
    val confirmed: Int, val waiting: Int, val offered: Int, val mine: String?, val expires: Long?,
    val members: List<Attendee>,
)

@Serializable
internal data class Step(val id: Int, val name: String, val activity: String)

@Serializable
internal data class VoyageView(
    val event: Int, val self: Int, val manager: Boolean, val revision: Int, val phase: EEventStatus,
    val from: Long, val to: Long, val activity: String, val days: List<DaySummary>, val services: List<Slot>,
    val participation: Choice?, val gear: List<Gear>, val needs: List<Need>, val supplies: List<Supply>,
    val gaps: List<Gap>, val lodgings: List<Lodge>, val steps: List<Step>, val stages: List<Stage>, val created: Int?,
)
