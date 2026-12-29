package hollybike.api

import hollybike.api.services.season.*
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import java.util.Base64

class SeasonFitTest : FunSpec({
    // Generated with the Garmin FIT SDK JS encoder 21.223 from two synthetic gravel samples.
    val input = Base64.getDecoder().decode("DgLnUsQAAAAuRklUYbFAAAAAAAQAAQIBAoQCAoQEBIYABP8AAQCAblpDQQAAFAAH/QSGAwECBwKEAASFAQSFBAECBQSGAYBuWkN7uACAxfccIDHYA0wAAAAAQgAAFAAG/QSGBwKEAASFAQSFBAECBQSGArxuWkPNAJDs9xwwWNgDUtCEAABDAAASAAf9BIYCBIYHBIYIBIYJBIYFAQIGAQIDvG5aQ4BuWkNg6gAAYOoAANCEAAACLkQAACIAA/0EhgAEhgEChAS8blpDYOoAAAEANR8=")
    test("device FIT with a missing pulse keeps gaps, units and the time origin on round trip") {
        val ride = SeasonFit.decode(input)
        ride.activity shouldBe "gravel"
        ride.seconds shouldBe 60
        ride.meters shouldBe 340
        ride.start shouldBe 1761065600000L
        ride.samples.map { it.heart } shouldBe listOf(123,null)
        ride.samples.map { it.power } shouldBe listOf(184,205)
        val output = SeasonFit.decode(SeasonFit.encode(ride, false))
        output shouldBe ride.copy(device = "HollyBike")
    }
    test("compressed records advance the full timestamp across a 32-second boundary") {
        // First record with a full timestamp ending in 30, then two compressed offsets 3 and 10.
        val data = Base64.getDecoder().decode("DCA3AEcAAAAuRklUQAAAAAABAAEAAARBAAAUAAL9BIYDAQIBHquQQVpCAAAUAAEDAQLDW8pcQwAAEgAEAgSGBQEABgEABwSGAx6rkEECB+AuAABJtA==")
        val ride = SeasonFit.decode(data)
        ride.samples.map { it.seconds } shouldBe listOf(0,5,12)
        ride.samples.map { it.heart } shouldBe listOf(90,91,92)
    }
    test("unsigned FIT power omits negative BLE values without altering the journal") {
        val ride = SeasonFit.decode(input)
        val raw = ride.copy(samples = listOf(ride.samples.first().copy(power = -7), ride.samples.last()))
        val exported = SeasonFit.decode(SeasonFit.encode(raw, false))
        exported.samples.map { it.power } shouldBe listOf(null,205)
        raw.samples.first().power shouldBe -7
    }
    test("a course is not reimported as a ride, incomplete or damaged files fail closed") {
        val course = SeasonFit.encode(SeasonFit.decode(input), true)
        course[14+6+6*3+1] shouldBe 6.toByte()
        shouldThrow<IllegalArgumentException> { SeasonFit.decode(course) }
        shouldThrow<IllegalArgumentException> { SeasonFit.decode(input.copyOf(input.size-1)) }
        shouldThrow<IllegalArgumentException> { SeasonFit.decode(input.copyOf().apply { this[42] = 127 }) }
    }
    test("indoor data exports without coordinates or route transfer") {
        val indoor = SeasonFit.decode(input).copy(indoor = true)
        val copy = SeasonFit.decode(SeasonFit.encode(indoor, false))
        copy.indoor shouldBe true
        copy.samples.all { it.lon == null && it.lat == null } shouldBe true
        shouldThrow<IllegalArgumentException> { SeasonFit.encode(indoor, true) }
    }
})
