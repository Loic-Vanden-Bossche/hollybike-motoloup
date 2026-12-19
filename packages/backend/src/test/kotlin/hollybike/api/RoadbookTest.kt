package hollybike.api

import hollybike.api.services.fuel.RoadGeometry
import hollybike.api.types.journey.*
import hollybike.api.services.roadbook.*
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe

class RoadbookTest : FunSpec({
    val a = listOf(5.9, 45.6)
    val b = listOf(5.9, 45.63)
    val input = LegRequest(a, b, "fast", avoidHighways = true, avoidTolls = true)
    val direct = Candidate(listOf(a, b), 3300.0, 300.0, .3)
    val bends = Candidate(listOf(a, listOf(5.91, 45.61), listOf(5.89, 45.62), b), 4800.0, 400.0, .8)
    val ridge = Candidate(listOf(a, listOf(5.91, 45.615), b), 3900.0, 450.0, .85)

    test("two-dimensional routes and stops export without inventing elevation") {
        val route = FeatureCollection(listOf(LineString(listOf(a, b)), Point(a))).toGpx()
        route.rte.single().rtePt.map { it.ele } shouldBe listOf(null, null)
        route.wpt.single().ele shouldBe null
    }

    test("invalid coordinates, coincident points, unknown profiles and excessive spans are refused") {
        input.valid() shouldBe true
        input.copy(end = listOf(5.0)).valid() shouldBe false
        input.copy(end = listOf(Double.NaN, 45.0)).valid() shouldBe false
        input.copy(end = a).valid() shouldBe false
        input.copy(end = listOf(1.0, 45.0)).valid() shouldBe false
        input.copy(profile = "racing").valid() shouldBe false
    }

    test("turn references follow the selected leg and collapse a roundabout to one entry") {
        val c = listOf(5.91, 45.6)
        val d = listOf(5.915, 45.6)
        val shape = listOf(a, c, d, b, c, a)
        val steps = listOf("A", "B", "B", "B", "C").mapIndexed { i, road ->
            IgnStep(300.0, mapOf("nom_1_gauche" to road, "nature" to
                if (i == 2 || i == 3) "Rond-point" else "Route à 1 chaussée"),
                RoadGeometry(shape.subList(i, i + 2)))
        }
        val path = IgnPath(1500.0, 150.0, RoadGeometry(shape), listOf(IgnPortion(steps)))
        val request = input.copy(end = a, avoidHighways = false, avoidTolls = false)
        val candidate = path.checked(request)!!
        candidate.junctions shouldBe listOf(RoadJunction(1, "B", false), RoadJunction(2, "C", true))
        val planner = RoadbookPlanner({ _, _ -> candidate }, { null })
        planner.plan(input.copy(avoidTolls = false))?.junctions shouldBe candidate.junctions
        path.copy(portions = listOf(IgnPortion(steps.map { it.copy(geometry = null) })))
            .checked(request)?.junctions shouldBe emptyList()
    }

    test("avoidance checks every road, including a toll outside a motorway") {
        val attr = mapOf("acces_vehicule_leger" to "Libre", "cpx_classement_administratif" to "Départementale")
        fun path(last: Map<String, String?>) = IgnPath(3300.0, 300.0, RoadGeometry(direct.shape),
            listOf(IgnPortion(listOf(IgnStep(3298.0, attr), IgnStep(2.0, last)))))
        path(attr).checked(input)?.shape shouldBe direct.shape
        path(emptyMap()).checked(input) shouldBe null
        val paid = path(attr + ("acces_vehicule_leger" to "A péage"))
        paid.checked(input) shouldBe null
        paid.checked(input.copy(avoidTolls = false))?.meters shouldBe 3300.0
        path(attr + ("cpx_classement_administratif" to "Autoroute")).checked(input) shouldBe null
        path(attr).copy(distance = 5000.0).checked(input) shouldBe null
        path(attr).checked(input.copy(start = b)) shouldBe null
    }

    test("the selected road follows measured curvature or terrain with bounded detours") {
        val planner = RoadbookPlanner({ _, v -> listOf(direct, bends, ridge)[v.ordinal] },
            { points -> List(points.size) { if (it == points.lastIndex - 5) 1100.0 else 300.0 } })
        planner.plan(input)?.shape shouldBe direct.shape
        planner.plan(input.copy(profile = "winding"))?.shape shouldBe bends.shape
        val scenic = planner.plan(input.copy(profile = "scenic"))
        scenic?.shape shouldBe ridge.shape
        scenic?.relief shouldBe true
        scenic?.alternatives shouldBe 3
    }

    test("a failed variant or missing elevations never fabricate a connecting segment") {
        val planner = RoadbookPlanner({ _, v -> when (v) {
            Variant.Direct -> direct
            Variant.Secondary -> error("unavailable")
            Variant.Short -> bends.copy(seconds = 9999.0)
        } }, { null })
        planner.plan(input.copy(profile = "scenic")) shouldBe RoadLeg(direct.shape, 3300, 300, 1, false)
        val blocked = RoadbookPlanner({ _, _ -> null }, { null })
        blocked.plan(input) shouldBe null
    }
})
