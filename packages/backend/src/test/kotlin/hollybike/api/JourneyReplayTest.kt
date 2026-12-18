package hollybike.api

import hollybike.api.types.event.participation.TUserJourney
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import kotlin.time.Instant
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject

class JourneyReplayTest : FunSpec({
	val solo = TUserJourney(id = 9, file = "track", createdAt = Instant.parse("2026-03-07T08:00:00Z"))

	test("A recorded step exposes the event and step identifiers to the player") {
		val ride = solo.copy(eventId = 41, stepId = 12)
		val fields = Json.parseToJsonElement(Json.encodeToString(ride)).jsonObject
		fields["event_id"].toString() shouldBe "41"
		fields["step_id"].toString() shouldBe "12"
	}

	test("Older or detached recordings remain playable without event context") {
		val old = Json.decodeFromString<TUserJourney>("""{"id":9,"file":"track","created_at":"2026-03-07T08:00:00Z"}""")
		old shouldBe solo
	}
})
