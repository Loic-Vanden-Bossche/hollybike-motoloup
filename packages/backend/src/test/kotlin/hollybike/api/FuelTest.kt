package hollybike.api

import hollybike.api.services.fuel.*
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.kotest.assertions.throwables.shouldThrow
import java.io.ByteArrayOutputStream
import java.time.Instant
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

class FuelTest : FunSpec({
    test("feed reads French local dates and never offers a fuel in active shortage") {
        val raw = """
            <pdv_liste><pdv id="123" latitude="4570000" longitude="590000" pop="A">
            <ville>Grésy</ville><adresse>Route du lac</adresse>
            <horaires automate-24-24="1"/>
            <prix nom="E10" maj="2026-07-14 08:15:00" valeur="1.899"/>
            <rupture nom="SP98" type="temporaire" fin=""/>
            <prix nom="SP98" maj="2026-07-13 12:00:00" valeur="2.109"/>
            </pdv></pdv_liste>
        """.trimIndent()
        val out = ByteArrayOutputStream()
        ZipOutputStream(out).use {
            it.putNextEntry(ZipEntry("stations.xml"))
            it.write(raw.toByteArray())
        }
        readStations(out.toByteArray()).single() shouldBe FuelStation(
            123, listOf(5.9, 45.7), "Grésy", "Route du lac", true, true,
            mapOf("E10" to FuelPrice(1.899, Instant.parse("2026-07-14T06:15:00Z").toEpochMilli())),
        )
        shouldThrow<IllegalArgumentException> { readStations(byteArrayOf()) }
    }

    val start = listOf(5.9,45.68)
    val mid = listOf(5.9,45.69)
    val end = listOf(5.9,45.70)
    val station = FuelStation(1, listOf(5.91,45.69), "Aix", "Port", false, true, emptyMap())
    test("detour compares identical directed anchors via pump versus original road") {
        val stops = mutableListOf<List<Double>?>()
        val service = FuelRouting { from, to, stop, avoid ->
            from shouldBe start
            to shouldBe end
            avoid shouldBe true
            stops += stop
            val point = requireNotNull(stop)
            val extra = if (point == mid) 0.0 else 120.0
            RoadPath(2200.0 + extra * 5, 192.0 + extra, RoadGeometry(listOf(from, point, to)),
                listOf(RoadLeg(1100.0, 100.0, point.joinToString(",")), RoadLeg(1100.0, 92.0, to.joinToString(","))))
        }
        val trip = FuelTrip(1, start, true, mid, end)
        val route = service.calculate(trip, station)!!
        route.extraMeters shouldBe 600
        route.extraSeconds shouldBe 120
        service.calculate(trip, station) shouldBe route
        stops shouldBe listOf(station.point, mid)
        service.calculate(trip, station.copy(highway = true)) shouldBe null
        service.calculate(trip.copy(start = listOf(4.0,45.0)), station) shouldBe null
        trip.copy(end = null).valid() shouldBe false
    }

    test("access routes have no detour and invalid road snaps are rejected") {
        val service = FuelRouting { from, to, _, _ ->
            RoadPath(1500.0, 180.0, RoadGeometry(listOf(from, to)), emptyList())
        }
        val trip = FuelTrip(1, start)
        service.calculate(trip, station)!!.extraMeters shouldBe null
        service.calculate(trip.copy(via = mid, end = end), station) shouldBe null
    }
})
