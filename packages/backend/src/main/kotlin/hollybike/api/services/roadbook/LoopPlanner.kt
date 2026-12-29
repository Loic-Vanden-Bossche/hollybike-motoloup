package hollybike.api.services.roadbook

import hollybike.api.services.fuel.validPoint
import hollybike.api.services.notifications.ForecastPoint
import hollybike.api.types.event.activities
import hollybike.api.types.event.levels
import hollybike.api.types.journey.calculateDistance
import kotlinx.coroutines.*
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject
import kotlin.math.*

@Serializable
internal data class LoopRequest(
    val start: List<Double>, val activity: String, val departure: Long,
    val end: List<Double>? = null, val via: List<List<Double>> = emptyList(),
    val deadline: Long? = null, val pause: Int = 0, val margin: Int = 0, val km: Int? = null,
    val profile: String = "fast", val avoidHighways: Boolean = false, val avoidTolls: Boolean = false,
    val avoid: List<List<Double>> = emptyList(), val kph: Double? = null, val maxAscent: Int? = null,
    val trailPercent: Int? = null, val technical: String? = null, val tailwind: Boolean = false,
    val budget: Double? = null, val liters: Double? = null, val price: Double? = null,
) {
    val bike get() = activity != "moto"
    val available get() = deadline?.let { floor((it - departure) / 60000.0).toInt() - pause - margin }
    fun valid() = activity in activities && start.validPoint() && (end == null || end.validPoint()) &&
        via.size <= 10 && via.all { it.validPoint() } && avoid.size <= 8 && avoid.all { it.validPoint() } &&
        departure in 0..4102444799999L && (deadline == null || deadline in 0..4102444799999L) &&
        pause in 0..720 && margin in 0..720 && (via.isNotEmpty() || deadline != null || km != null) &&
        (km == null || km in 2..500) && profile in setOf("fast", "scenic", "winding") &&
        (!bike || ((technical == null || technical in levels) && (trailPercent == null || trailPercent in 0..100) &&
            (kph == null || kph in 3.0..60.0) && (maxAscent == null || maxAscent in 0..20000))) &&
        (bike || (budget == null || budget in 0.0..10000.0 && liters != null && price != null) &&
            (liters == null || liters in 0.1..100.0) && (price == null || price in 0.01..100.0))
}

@Serializable
internal data class LoopChoice(
    val name: String, val legs: List<RoadLeg>, val meters: Int, val seconds: Int, val arrival: Long,
    val spare: Int?, val compatible: Boolean, val issues: List<String>, val ascent: Int?,
    val trailPercent: Int?, val knownPercent: Int?, val cost: Double?, val wind: Double?, val detail: String,
)

@Serializable
internal data class LoopResults(val available: Int?, val choices: List<LoopChoice>, val issues: List<String>)

private fun distance(a: List<Double>, b: List<Double>) = calculateDistance(listOf(a, b))

// Approximate targets only. Times and costs in the response always come from
// all returned road legs. A different destination is never silently replaced.
private fun LoopRequest.targets(): List<List<List<Double>>> {
    val finish = end ?: start
    if (via.isNotEmpty()) return listOf(via + listOf(finish))
    val speed = if (bike) kph ?: when (activity) {
        "road" -> 23.0
        "gravel" -> 18.0
        "mtb" -> 12.0
        else -> 15.0
    } else 56.0
    val requested = min(km?.toDouble() ?: 500.0, available?.let { it * speed / 60 } ?: 500.0)
    val span = distance(start, finish)
    val angle = if (span < 100) 0.0 else atan2(
        (finish[1] - start[1]), (finish[0] - start[0]) * cos(Math.toRadians(start[1])),
    )
    fun move(point: List<Double>, direction: Double, meters: Double) = listOf(
        point[0] + meters * cos(direction) / (111195 * cos(Math.toRadians(point[1]))),
        point[1] + meters * sin(direction) / 111195,
    )
    return listOf(.96, .78, .55).mapIndexed { i, ratio ->
        val length = max(1000.0, requested * 1000 * ratio)
        if (span > 100) {
            if (i == 2) listOf(finish)
            else {
                val center = move(start, angle, span / 2)
                val width = sqrt(max(0.0, (length / 1.26).pow(2) - span * span)) / 2
                listOf(move(center, angle + if (i == 0) PI/2 else -PI/2, max(120.0, width)), finish)
            }
        } else {
            // Different bearings also explore alternatives when a valley ends
            // or one of the proposed intermediate targets is inaccessible.
            val heading = i * 2 * PI / 3 + .24
            listOf(move(start, heading, length / 4.1), move(start, heading + PI / 3, length / 4.1), finish)
        }
    }
}

private data class Attempt(val legs: List<RoadLeg> = emptyList(), val issue: String? = null)

private suspend fun LoopRequest.tryRoute(
    targets: List<List<Double>>, route: suspend (LegRequest) -> RoadLeg?,
): Attempt {
    val legs = mutableListOf<RoadLeg>()
    var here = start
    for ((i, target) in targets.withIndex()) {
        val finish = i == targets.lastIndex
        val from = if (i == 0) "départ" else "lieu $i"
        val to = if (finish) "arrivée" else "lieu ${i + 1}"
        val problem = "Liaison $from → $to"
        if (target.validPoint() && distance(here, target) < 20 && via.isNotEmpty() &&
            (finish && legs.isNotEmpty() || i == 0)) continue
        val closing = finish && (end == null || end == start)
        val next = if (closing) legs.firstOrNull()?.shape?.first() ?: target else target
        val request = LegRequest(here, next, if (bike) "fast" else profile, avoidHighways, avoidTolls,
            avoid, activity, if (!bike) null else if (maxAscent != null) "flat" else "direct",
            if (bike) trailPercent else null, if (bike) technical else null, if (bike) kph else null,
            automaticTarget = !finish && via.isEmpty())
        if (!request.valid()) return Attempt(issue = "$problem impossible. Vérifiez la distance et les points choisis.")
        val leg = try {
            route(request)
        } catch (e: CycleUnavailable) {
            throw e
        } catch (_: Exception) {
            currentCoroutineContext().ensureActive()
            return Attempt(issue = "$problem indisponible. Réessayez le calcul.")
        } ?: return Attempt(issue = "$problem sans passage compatible avec les exclusions.")
        if (legs.isNotEmpty() && distance(here, leg.shape.first()) > 5 ||
            closing && distance(next, leg.shape.last()) > 5 || bike && leg.cycle == null) {
            return Attempt(issue = "$problem incomplète. Aucun raccord ajouté.")
        }
        legs.add(leg)
        here = leg.shape.last()
    }
    if (legs.isEmpty()) return Attempt(issue = "Choisissez des lieux distincts du départ.")
    if (legs.sumOf { it.shape.size } > 30000) return Attempt(issue = "Parcours trop détaillé. Rapprochez les étapes.")
    return Attempt(legs)
}

private fun LoopRequest.evaluate(legs: List<RoadLeg>): LoopChoice {
    val meters = legs.sumOf { it.meters }
    val seconds = legs.sumOf { it.seconds }
    val arrival = departure + seconds * 1000L + pause * 60000L
    val spare = deadline?.let { floor((it - arrival) / 60000.0).toInt() }
    val ascent = if (legs.all { it.cycle?.ascent != null }) legs.sumOf { it.cycle!!.ascent!! } else null
    val cost = if (bike || liters == null || price == null) null else ceil(meters * liters * price / 1000.0) / 100
    val known = if (!bike) null else legs.sumOf { it.cycle!!.knownPercent * it.meters.toDouble() }.div(meters).roundToInt()
    var trail = 0.0
    var classified = 0.0
    if (bike) for (leg in legs) {
        for (part in leg.cycle!!.terrain) if (part.kind != "unknown") {
            val length = calculateDistance(leg.shape.subList(part.from, part.to + 1))
            classified += length
            if (part.kind == "trail") trail += length
        }
    }
    val trails = if (classified == 0.0) null else (100 * trail / classified).roundToInt()
    val issues = buildList {
        if (spare != null && spare < margin) add("Il manque ${margin - spare} min pour conserver la marge.")
        if (bike && maxAscent != null) {
            if (ascent == null) add("Montée inconnue. Le plafond ne peut pas être vérifié.")
            else if (ascent > maxAscent) add("Montée supérieure de ${ascent - maxAscent} m au plafond.")
        }
        if (!bike && budget != null && cost != null && cost > budget) add("Budget carburant dépassé.")
    }
    val detail = when {
        bike && trails == null -> "Nature des chemins inconnue"
        bike -> "$trails % de pistes sur les voies identifiées"
        profile == "scenic" -> if (legs.all { it.relief }) "Panorama estimé par le relief" else "Panorama recherché, relief partiel"
        profile == "winding" -> "Préférence pour les virages et les routes rurales"
        else -> "Priorité au temps de trajet"
    }
    return LoopChoice("", legs, meters, seconds, arrival, spare, issues.isEmpty(), issues,
        ascent, trails, known, cost, null, detail)
}

internal suspend fun findLoops(
    input: LoopRequest,
    route: suspend (LegRequest) -> RoadLeg?,
    forecast: suspend (List<ForecastPoint>) -> Map<ForecastPoint, JsonObject> = PassageForecast::fetch,
): LoopResults = coroutineScope {
    require(input.valid())
    val available = input.available
    fun none(reason: String) = LoopResults(available, emptyList(), listOf(reason))
    if (input.deadline != null && input.deadline <= input.departure) {
        return@coroutineScope none("Le retour doit suivre le départ. Sélectionnez le lendemain si nécessaire.")
    }
    if (input.deadline != null && input.deadline - input.departure > 48 * 3600000L) {
        return@coroutineScope none("Choisissez une heure de retour dans les 48 heures suivant le départ.")
    }
    if (available != null && available <= 0) {
        return@coroutineScope none("Les pauses et la marge ne laissent aucun temps de roulage.")
    }
    val attempts = input.targets().map { targets -> async { input.tryRoute(targets, route) } }.awaitAll()
    val routes = attempts.filter { it.issue == null }.distinctBy { result -> result.legs.map { it.shape } }
        .map { input.evaluate(it.legs) }
    val winds = if (input.bike && input.tailwind && routes.isNotEmpty()) {
        val samples = routes.map {
            SlotRoute("", it.legs.last().shape, it.legs.last().seconds).passages().last()
        }
        val data = forecast(samples.map { it.grid }.distinct())
        samples.mapIndexed { i, sample ->
            sample.sample(routes[i].arrival - sample.delay, data[sample.grid]).wind?.let { -it }
        }
    } else emptyList()
    fun score(option: LoopChoice): Double {
        val target = input.km?.let { it * 1000.0 } ?: 0.0
        val distance = if (target > 0) abs(target - option.meters) / target else 0.0
        val time = if (target == 0.0 && available != null) abs(1 - option.seconds / (available * 60.0)) else 0.0
        val terrain = if (input.bike && input.trailPercent != null)
            option.trailPercent?.let { abs(it - input.trailPercent) / 100.0 } ?: 1.0 else 0.0
        val wind = (option.wind ?: 0.0).coerceIn(-50.0, 50.0) / 100.0
        return distance + time + terrain - wind
    }
    val ranked = routes.mapIndexed { i, r -> r.copy(wind = winds.getOrNull(i)) }
        .sortedWith(compareByDescending<LoopChoice> { it.compatible }.thenBy(::score))
    val choices = ranked.mapIndexed { i, item ->
        val difference = (item.seconds - ranked.first().seconds) / 60.0
        val detail = buildList {
            add(item.detail)
            if (i > 0 && abs(difference) >= 1) add("${abs(difference).roundToInt()} min de ${if (difference > 0) "plus" else "moins"} que A")
            if (input.bike && input.tailwind && item.wind == null) add("Vent non couvert")
        }
        item.copy(name = ('A' + i).toString(), detail = detail.joinToString(" · "))
    }
    LoopResults(available, choices, attempts.mapNotNull { it.issue }.distinct())
}
