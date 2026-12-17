/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.types.event

import hollybike.api.repository.Event
import kotlin.time.Clock
import kotlin.time.Instant
import kotlin.time.Duration.Companion.hours

enum class EEventStatus(val value: Int) {
	Pending(1),
	Scheduled(2),
	Cancelled(3),
	Finished(4),
	Now(5);

	companion object {
		operator fun get(value: Int) = EEventStatus.entries.first { it.value == value }

		fun fromEvent(event: Event): EEventStatus =
			at(event.status, event.startDateTime, event.endDateTime, Clock.System.now())

		internal fun at(status: EEventStatus, start: Instant, end: Instant?, now: Instant): EEventStatus {
			if (status != Scheduled || start > now) return status
			return if (now < (end ?: start + 4.hours)) Now else Finished
		}
	}
}
