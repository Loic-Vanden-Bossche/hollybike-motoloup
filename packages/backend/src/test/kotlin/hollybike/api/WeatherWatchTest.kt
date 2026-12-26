package hollybike.api

import hollybike.api.services.notifications.*
import hollybike.api.types.websocket.NotificationBody
import hollybike.api.types.websocket.RideReminderNotification
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import kotlinx.serialization.json.jsonObject
import java.time.Instant

class WeatherWatchTest : FunSpec({
    val a = ForecastPoint.from(45.57643, 5.91234)!!
    val b = ForecastPoint.from(46.0152, -2.18977)!!
    val departure = Instant.parse("2026-07-14T08:30:00Z")
    val time = departure.epochSecond - 1800
    val slots = listOf(ForecastSlot(a, departure, "Départ"), ForecastSlot(b, departure.plusSeconds(3600), "Arrivée"))
    fun forecast(code: Int = 0, temp: Int = 18, gust: Int = 12, rain: Int = 0) = """{
        "hourly": {
            "time": [$time,${time+3600},${time+7200}],
            "temperature_2m": [$temp, 7, 8],
            "weather_code": [$code, 71, 3],
            "wind_gusts_10m": [120, $gust, 10],
            "precipitation": [10, $rain, 0]
        }
    }"""

    test("public requests use rounded points only, no event or account details") {
        ForecastPoint.from(Double.NaN, 1.0) shouldBe null
        ForecastPoint.from(48.0, -181.0) shouldBe null
        RideForecast.url(listOf(a,b)).startsWith(
            "https://api.open-meteo.com/v1/forecast?latitude=45.58,46.02&longitude=5.91,-2.19&hourly="
        ) shouldBe true
    }

    test("the previous hour of rain and gusts does not trigger a dry departure warning") {
        val safe = RideForecast.decode(listOf(a), forecast(temp = 3, gust = 59, rain = 4))
        RideForecast.message(slots, safe) shouldBe null
        RideForecast.message(slots, emptyMap()) shouldBe null
        val gaps = RideForecast.decode(listOf(a), """{"hourly":{"time":[$time,${time+7200}],"wind_gusts_10m":[0,111]}}""")
        RideForecast.message(slots, gaps) shouldBe null
        shouldThrow<IllegalArgumentException> { RideForecast.decode(listOf(a,b), forecast()) }
    }

    test("hourly risks match route and guidance thresholds including ice, fog and thunderstorms") {
        fun risks(code: Int, temp: Int = 10, gust: Int = 4, rain: Int = 0) = RideForecast.hazards(
            RideForecast.decode(listOf(a), forecast(code, temp, gust, rain)).getValue(a), departure
        )
        risks(0, 2, 60, 5) shouldBe listOf("risque de gel", "fortes rafales", "forte pluie")
        risks(48) shouldBe listOf("risque de gel", "brouillard")
        risks(66, 0) shouldBe listOf("pluie verglaçante")
        risks(99, rain = 10) shouldBe listOf("orage")
        risks(82) shouldBe listOf("forte pluie")
    }

    test("one combined alert for both endpoints, including loops with a later return") {
        val warnings = RideForecast.decode(listOf(a,b), "[${forecast(95)},${forecast()}]")
        val text = "Départ · orage. Arrivée · neige. Prévisions Open-Meteo."
        RideForecast.message(slots, warnings) shouldBe text
        RideForecast.message(slots.map { it.copy(point = a) }, warnings) shouldBe text
    }

    test("weather notices persist the event target and obey quiet and mute preferences") {
        val notice: NotificationBody = RideReminderNotification(9, "Tour", "weather", departure.toEpochMilli(), "Orage")
        val item = json.decodeFromString<NotificationBody>(json.encodeToString(notice)).describe()
        item.body shouldBe "Orage"
        item.event shouldBe 9
        item.departure shouldBe departure.toEpochMilli()
        item.category shouldBe "weather"
        val prefs = AlertSettings(muted = setOf("weather"))
        prefs.validate()
        prefs.allows(item.category, departure) shouldBe false
        prefs.allows("hour", departure) shouldBe true
        AlertSettings(quiet = true).allows(item.category, Instant.parse("2026-07-14T23:00:00Z")) shouldBe false
        val prior = json.parseToJsonElement(json.encodeToString<NotificationBody>(
            RideReminderNotification(9, "Tour", "day", 42)
        )).jsonObject
        prior.containsKey("forecast") shouldBe false
    }
})
