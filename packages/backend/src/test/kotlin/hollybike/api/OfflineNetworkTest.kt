package hollybike.api

import hollybike.api.routing.controller.RescueCell
import hollybike.api.routing.controller.isNetwork
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe

class OfflineNetworkTest : FunSpec({
    test("only small grid cells and fixed road and restriction queries leave the server") {
        val cell = RescueCell(45.2, 5.85, 45.25, 5.90)
        cell.query() shouldBe """[out:json][timeout:25];(way[highway](45.2,5.85,45.25,5.9);rel["type"="restriction"](45.2,5.85,45.25,5.9););(._;>;);out body qt;"""
        for (bad in listOf(cell.copy(north=45.4), cell.copy(west=5.81), cell.copy(south=45.3),
            cell.copy(east=180.5), cell.copy(south=Double.NaN))) {
            shouldThrow<IllegalArgumentException> { bad.query() }
        }
    }
    test("refuse incomplete, timed out and undated data even after a successful HTTP response") {
        val data = """"osm3s":{"timestamp_osm_base":"2026-04-04T20:55:12Z"},"elements":[]"""
        isNetwork("{$data}".encodeToByteArray()) shouldBe true
        for (raw in listOf("{$data,\"remark\":\"timeout\"}", "{\"elements\":[]}", "<html>", "{}")) {
            isNetwork(raw.encodeToByteArray()) shouldBe false
        }
    }
})
