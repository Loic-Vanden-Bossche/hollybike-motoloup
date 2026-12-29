package hollybike.api

import hollybike.api.services.roadbook.*
import hollybike.api.services.rider.*
import hollybike.api.types.event.Difficulty
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import kotlinx.serialization.json.*

private val cycling = LegRequest(listOf(5.0, 45.0), listOf(5.02, 45.0), "fast", true, true, activity = "road")

private fun leg(first: String, second: String) = """
    {"type":"FeatureCollection","features":[{
      "type":"Feature","properties":{"track-length":"1573","filtered ascend":"21","total-time":"390",
        "voicehints":[[1,2,0,786.5,-93]],
        "messages":[
          ["Longitude","Latitude","Elevation","Distance","WayTags","NodeTags"],
          ["5010000","45000000","300","786","$first",""],
          ["5020000","45000000","321","787","$second",""]
        ]},
      "geometry":{"type":"LineString","coordinates":[[5,45,300],[5.01,45,300],[5.02,45,321]]}
    }]}
""".trimIndent()

class CycleRoutingTest : FunSpec({
    test("bike routing fails closed before IGN even when disabled or no candidate survives") {
        val planner = RoadbookPlanner({ _, _ -> error("car called") }, { error("IGN called") })
        shouldThrow<CycleUnavailable> { planner.plan(cycling) }
        val empty = RoadbookPlanner({ _, _ -> error("car called") }, { error("IGN called") }, { null })
        empty.plan(cycling) shouldBe null
        cycling.copy(activity = "unknown").valid() shouldBe false
        cycling.copy(activity = "moto", variant = "flat").valid() shouldBe false
        cycling.copy(kph = Double.NaN).valid() shouldBe false
        cycling.copy(trailPercent = 101).valid() shouldBe false
    }

    test("variants use only cycling profiles, preserve exclusions and prefer the requested ground") {
        for ((activity, profile) in mapOf("road" to "fastbike", "gravel" to "gravel", "mtb" to "mtb",
            "hybrid" to "trekking", "leisure" to "trekking")) {
            val input = cycling.copy(activity = activity, avoid = listOf(listOf(5.01, 45.0)))
            input.brouterParams()["profile"] shouldBe profile
            input.brouterParams()["nogos"] shouldBe "5.01,45.0,200"
            input.copy(variant = "flat").brouterParams()["profile:uphillcost"] shouldBe "120"
            (input.brouterParams() == input.copy(variant = "cycleways").brouterParams()) shouldBe false
        }
        cycling.copy(activity = "gravel", trailPercent = 80).brouterParams()["profile:prefer_unpaved_paths"] shouldBe "true"
    }

    test("decode BRouter geometry, gaps in documented facilities and elevation samples") {
        val fixture = leg("highway=cycleway surface=asphalt smoothness=excellent", "")
        val path = requireNotNull(decodeCycleLeg(cycling.copy(kph = 18.0), fixture))
        path.seconds shouldBe 315
        path.cycle?.cyclePercent shouldBe 50
        path.cycle?.knownPercent shouldBe 50
        path.cycle?.ascent shouldBe 21
        path.cycle?.elevations shouldBe listOf(300.0, 300.0, 321.0)
        path.cycle?.terrain shouldBe listOf(Terrain(0, 1, "asphalt", "cycleway", "easy"),
            Terrain(1, 2, "unknown", "unknown", null))
        path.junctions shouldBe listOf(RoadJunction(1, "", false))
        decodeCycleLeg(cycling, fixture.replace("[5,45,300]", "[5,45]"))?.cycle?.ascent shouldBe null
        decodeCycleLeg(cycling, fixture.replace("5010000", "5011111")) shouldBe null
        decodeCycleLeg(cycling.copy(avoid = listOf(listOf(5.015, 45.0))), fixture) shouldBe null
    }

    test("reject forbidden access, wrong direction, inaccessible stairs and excessive technical level") {
        val ok = "highway=cycleway"
        for (blocked in listOf("highway=motorway", "bicycle=no", "access=private",
            "reversedirection=yes oneway=yes", "oneway=-1", "highway=steps")) {
            decodeCycleLeg(cycling, leg(ok, blocked)) shouldBe null
        }
        val legal = leg("oneway=yes reversedirection=yes oneway:bicycle=no highway=cycleway", "bicycle=dismount")
        decodeCycleLeg(cycling, legal)?.cycle?.terrain?.last()?.kind shouldBe "walk"
        val trail = leg("highway=track surface=gravel mtb:scale=2", ok)
        val mtb = cycling.copy(activity = "mtb", technical = "moderate")
        decodeCycleLeg(mtb, trail) shouldBe null
        decodeCycleLeg(mtb.copy(technical = "hard"), trail)?.cycle?.terrain?.first()?.technical shouldBe "hard"
    }

    test("cycle snapshots never imply an active motorbike and corrections preserve raw GPS") {
        val snapshot = Json.parseToJsonElement("""{"activity":"road","walking":[[1000,2000,"walk"]]}""").jsonObject
        validateActivity("road", 0, snapshot)
        validateActivity("moto", null, null)
        shouldThrow<IllegalArgumentException> { validateActivity("road", 5, snapshot) }
        shouldThrow<IllegalArgumentException> { validateActivity("mtb", 0, snapshot) }
        shouldThrow<IllegalArgumentException> { validateActivity("moto", null, snapshot) }
        shouldThrow<IllegalArgumentException> { validateActivity("road", 0, buildJsonObject { put("a", "x".repeat(16384)) }) }
        Difficulty(effort = "moderate", technical = "easy", climbMeters = 920).valid() shouldBe true
        Difficulty(waterGapMeters = -1).valid() shouldBe false
        Difficulty().encoded() shouldBe null
    }
})
