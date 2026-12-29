package hollybike.api

import hollybike.api.services.roadbook.*
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject

private fun sampleLeg(input: LegRequest, seconds: Int = 2700, ascent: Int? = 80) = RoadLeg(
    listOf(input.start, input.end), 12000, seconds, 1, true,
    cycle = if (input.activity == "moto") null else CycleLeg("direct", ascent, 0, 100,
        listOf(Terrain(0, 1, "gravel", "trail", "easy")), listOf(120.0, 200.0)),
)

class LoopPlannerTest : FunSpec({
    val home = listOf(6.101, 45.20)
    val evening = 23L * 3600000
    val wish = LoopRequest(home, "road", evening, deadline = evening + 180 * 60000,
        pause = 30, margin = 15, maxAscent = 500)

    test("night ride keeps 135 minutes, 30 min of breaks and 15 min spare down to the second") {
        val result = findLoops(wish, { sampleLeg(it) })
        result.available shouldBe 135
        result.choices.size shouldBe 3
        result.choices.forEach {
            it.arrival shouldBe evening + 165 * 60000
            it.compatible shouldBe true
            it.spare shouldBe 15
            it.ascent shouldBe 240
            it.trailPercent shouldBe 100
            it.legs.last().shape.last() shouldBe home
        }
        val late = findLoops(wish, { sampleLeg(it, 2701) })
        late.choices.all { !it.compatible && it.spare == 14 } shouldBe true
        for (limit in listOf(evening - 1, evening + 45 * 60000, evening + 49 * 3600000)) {
            val rejected = findLoops(wish.copy(deadline = limit), { error("must not send a route") })
            rejected.choices.isEmpty() shouldBe true
            rejected.issues.isNotEmpty() shouldBe true
        }
    }

    test("only the chosen practice constrains results, unknown ascent fails closed and preferences remain soft") {
        val bike = wish.copy(trailPercent = 10, budget = 1.0, liters = 8.0, price = 2.0, profile = "scenic")
        val response = findLoops(bike, {
            it.profile shouldBe "fast"
            sampleLeg(it)
        })
        response.choices.first().compatible shouldBe true
        response.choices.first().cost shouldBe null
        findLoops(wish, { sampleLeg(it, ascent = null) }).choices.first().compatible shouldBe false
        findLoops(wish, { sampleLeg(it, ascent = 200) }).choices.first().compatible shouldBe false
        val moto = findLoops(bike.copy(activity = "moto"), {
            it.trailPercent shouldBe null
            it.profile shouldBe "scenic"
            sampleLeg(it)
        }).choices.first()
        moto.cost shouldBe 5.76
        moto.compatible shouldBe false
    }

    test("ordered wishes preserve the failing link and never join missing legs") {
        val wishes = listOf(listOf(6.2, 45.2), listOf(6.3, 45.2))
        val stop = listOf(6.4, 45.2)
        val selected = wish.copy(via = wishes, end = stop)
        val ordered = findLoops(selected, { sampleLeg(it) })
        ordered.choices.single().legs.map { it.shape.last() } shouldBe wishes + listOf(stop)
        val broken = findLoops(selected, { if (it.end == wishes.last()) null else sampleLeg(it) })
        broken.choices.isEmpty() shouldBe true
        broken.issues.single().contains("lieu 1 → lieu 2") shouldBe true
    }

    test("weather uses travel time with scheduled stops, UTC rain intervals and missing forecasts") {
        val path = SlotRoute("A", listOf(home, listOf(6.101, 45.30)), 3600, 20, listOf(TimedStop(4000, 20)))
        val hours = Json.parseToJsonElement("""{"time":[0,3600,7200],"wind_direction_10m":[0,180,null],
            "wind_speed_10m":[20,17,null],"wind_gusts_10m":[70,30,51],"precipitation":[0,1.5,0]}""").jsonObject
        val slots = compareSlots(SlotRequest(listOf(path), listOf(0L, 10800000L))) { points ->
            points.associateWith { hours }
        }.slots
        slots.first().arrival shouldBe 4800000L
        val list = slots.first().samples
        list[1].at shouldBe 900000L
        list[2].at shouldBe 3000000L
        list.first().wind shouldBe 20.0
        list.first().rain shouldBe 1.5
        list.last().wind shouldBe -17.0
        list.last().exposed shouldBe true
        slots.last().samples.all { it.wind == null && it.rain == null && it.exposed == null } shouldBe true
    }
})
