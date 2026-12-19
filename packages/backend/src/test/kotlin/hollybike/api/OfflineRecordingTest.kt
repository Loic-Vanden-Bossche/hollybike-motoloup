package hollybike.api

import hollybike.api.services.OfflineRecording
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe

class OfflineRecordingTest : FunSpec({
    val first = listOf(5000L, 593000, 4555500, 3400, 80, -1)
    val next = listOf(10000L, 593001, 4555550, 3402, 45, 870)
    val ride = OfflineRecording(1, 5, 2, listOf(first, next))
    test("restore recorded time, precision, longitude and speed without fabricating a sensor reading") {
        val samples = ride.samples(11000)
        samples.first().lon shouldBe 5.93
        samples.first().lat shouldBe 45.555
        samples.first().speedMps shouldBe null
        samples.last().speedMps shouldBe 8.7
        samples.last().accuracyM shouldBe 4.5
        samples.last().timeMillis shouldBe 10000L
    }
    test("read legacy journals and freeze the departure bike independently of live sharing") {
        val legacy = kotlinx.serialization.json.Json.decodeFromString<OfflineRecording>(
            """{"owner":1,"event":5,"step":2,"points":[$first,$next]}"""
        )
        legacy shouldBe ride
        ride.copy(shared = true, bike = 34).samples(11000) shouldBe ride.samples(11000)
        shouldThrow<IllegalArgumentException> { ride.copy(bike = -1).samples(11000) }
    }
    test("reject short, out of order, future and malformed recordings") {
        for (invalid in listOf(listOf(first), listOf(first, first), listOf(next, first),
            listOf(first, next.take(4)), listOf(first, next + 1), listOf(first, listOf(500000L) + next.drop(1)),
            listOf(first, listOf(10000L, 18100000L) + next.drop(2)))) {
            shouldThrow<IllegalArgumentException> { ride.copy(points = invalid).samples(11000) }
        }
    }
})
