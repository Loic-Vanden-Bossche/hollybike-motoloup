package hollybike.api.services.trip

import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.ZoneOffset

@Serializable
internal data class Booking(
    val kind: String, val name: String, val note: String = "", val at: Long? = null, val confirmed: Boolean = false,
)

@Serializable
internal data class Room(val name: String, val guests: List<String>)

@Serializable
internal data class TripDay(
    val date: String, val title: String, val start: Long, val finish: Long,
    val offset: Int, val endOffset: Int, val budget: Int? = null,
    val steps: List<Int> = emptyList(), val bookings: List<Booking> = emptyList(), val rooms: List<Room> = emptyList(),
    val id: Int = 0,
) {
    // Days already stored before numeric IDs were introduced are upgraded on first edit.
    fun identified() = if (id > 0) this else copy(id = date.replace("-", "").toInt())

    private fun localDate(time: Long, minutes: Int): String {
        require(minutes in -720..840)
        return Instant.ofEpochMilli(time).atOffset(ZoneOffset.ofTotalSeconds(minutes * 60)).toLocalDate().toString()
    }

    fun validate(from: Long, to: Long, members: Set<String>, routes: Set<Int>) {
        require(title.isNotBlank() && title.length <= 100)
        require(start >= from && start < finish && finish <= to)
        require(localDate(start, offset) == date && localDate(finish, endOffset) == date)
        require(budget == null || budget >= 0)
        require(steps.distinct() == steps && routes.containsAll(steps))
        require(bookings.size <= 32 && bookings.count { it.kind == "stay" } <= 1)
        for (booking in bookings) {
            require(booking.kind in setOf("food", "stay", "other"))
            require(booking.name.isNotBlank() && booking.name.length <= 100 && booking.note.length <= 500)
            require(booking.at == null || booking.at in start..finish)
        }
        require(rooms.isEmpty() || bookings.any { it.kind == "stay" })
        require(rooms.all { it.name.isNotBlank() && it.name.length <= 60 && it.guests.isNotEmpty() })
        require(rooms.distinctBy { it.name.trim().lowercase() }.size == rooms.size)
        val people = rooms.flatMap { it.guests }
        require(people.distinct().size == people.size && members.containsAll(people))
    }
}

@Serializable
internal data class TripChange(
    val revision: Int, val date: String, val day: TripDay? = null, val confirmRemoval: Boolean = false,
)

@Serializable
internal data class TripPlan(
    val revision: Int, val self: Int, val manager: Boolean, val members: Map<String, String>, val days: List<TripDay>,
)

internal class TripDenied : RuntimeException()
internal class TripConflict : RuntimeException()
