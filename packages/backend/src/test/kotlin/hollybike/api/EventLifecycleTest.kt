package hollybike.api

import hollybike.api.types.event.EEventStatus
import hollybike.api.utils.writeCsvRow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import java.io.ByteArrayOutputStream
import kotlin.time.Duration.Companion.hours
import kotlin.time.Instant

class EventLifecycleTest : FunSpec({
	val departure = Instant.parse("2027-03-28T00:30:00Z")

	test("Only scheduled rides advance with time") {
		for (status in listOf(EEventStatus.Pending, EEventStatus.Cancelled, EEventStatus.Finished)) {
			EEventStatus.at(status, departure, null, departure + 8.hours) shouldBe status
		}
	}

	test("An explicit end and the default four hour end are exclusive") {
		EEventStatus.at(EEventStatus.Scheduled, departure, null, departure - 1.hours) shouldBe EEventStatus.Scheduled
		EEventStatus.at(EEventStatus.Scheduled, departure, null, departure) shouldBe EEventStatus.Now
		EEventStatus.at(EEventStatus.Scheduled, departure, null, departure + 4.hours) shouldBe EEventStatus.Finished
		EEventStatus.at(EEventStatus.Scheduled, departure, departure + 1.hours, departure + 1.hours) shouldBe EEventStatus.Finished
	}

	test("CSV fields retain quotes, commas, missing values and line breaks") {
		val output = ByteArrayOutputStream()
		output.writeCsvRow("Dîner, Rhône", "a\"b\nc", null, 4550)
		output.toString(Charsets.UTF_8) shouldBe "\"Dîner, Rhône\",\"a\"\"b\nc\",,4550\r\n"
	}
})
