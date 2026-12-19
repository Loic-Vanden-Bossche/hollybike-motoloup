package hollybike.api

import hollybike.api.services.rider.*
import hollybike.api.types.journey.*
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe

class RiderTest : FunSpec({
    val bike = Motorcycle(" Yamaha  ", "Ténéré 700", 2024, 689, 160, 45, "E10")
    test("validate garage fields in tenths of a litre") {
        bike.validated().brand shouldBe "Yamaha"
        for (invalid in listOf(bike.copy(brand = " "), bike.copy(year = 1300), bike.copy(cc = 0),
            bike.copy(tankDl = 0), bike.copy(consumptionDl = 450), bike.copy(fuel = "unknown"))) {
            shouldThrow<IllegalArgumentException> { invalid.validated() }
        }
        shouldThrow<IllegalArgumentException> { GarageEdit("save", photo = "eHl6").picture() }
    }
    test("bounded atlas traces keep endpoints and disconnected legs but no GPS telemetry") {
        val points = List(4000) { listOf(it / 1000.0, 45.0, 540.0, 90.0) }
        val trace = FeatureCollection(listOf(Feature(properties = null, geometry = LineString(points)),
            MultiLineString(listOf(points.take(2), listOf(listOf(920.0, 1.0), listOf(0.0, 3.0)))))).outline(42)
        trace.lines.size shouldBe 2
        (trace.lines.first().size <= 1024) shouldBe true
        trace.lines.first().first() shouldBe listOf(0.0, 45.0)
        trace.lines.first().last() shouldBe listOf(3.999, 45.0)
        trace.lines.last().last() shouldBe listOf(0.001, 45.0)
    }
})
