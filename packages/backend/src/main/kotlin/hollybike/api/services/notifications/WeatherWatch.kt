package hollybike.api.services.notifications

import hollybike.api.types.websocket.RideReminderNotification
import kotlinx.serialization.json.*
import okhttp3.OkHttpClient
import okhttp3.Request
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.io.IOException
import java.sql.Connection
import java.sql.ResultSet
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneOffset.UTC
import java.util.Locale
import java.util.concurrent.TimeUnit

/** Only published club waypoints are sampled. No trace, device location or account is sent. */
@ConsistentCopyVisibility
internal data class ForecastPoint private constructor(val lat: String, val lon: String) {
    companion object {
        fun from(latitude: Double, longitude: Double): ForecastPoint? {
            if (latitude !in -90.0..90.0 || longitude !in -180.0..180.0) return null
            return ForecastPoint("%.2f".format(Locale.ROOT, latitude), "%.2f".format(Locale.ROOT, longitude))
        }
    }
}

internal data class ForecastSlot(val point: ForecastPoint, val time: Instant, val label: String)

internal object RideForecast {
    private val client by lazy {
        OkHttpClient.Builder().followRedirects(false).callTimeout(8, TimeUnit.SECONDS).build()
    }

    // The scan starts no more than 3 h ahead. Allow 12 h to the scheduled finish,
    // a final measurement for rainfall and gusts, and an hour for rounding.
    fun url(points: List<ForecastPoint>): String =
        "https://api.open-meteo.com/v1/forecast?latitude=" + points.joinToString(",") { it.lat } +
            "&longitude=" + points.joinToString(",") { it.lon } +
            "&hourly=temperature_2m,weather_code,wind_gusts_10m,precipitation" +
            "&wind_speed_unit=kmh&temperature_unit=celsius&precipitation_unit=mm" +
            "&timezone=UTC&timeformat=unixtime&forecast_hours=18"

    fun fetch(points: List<ForecastPoint>): Map<ForecastPoint, JsonObject> {
        val request = Request.Builder().url(url(points)).header("User-Agent", "HollyBike/ride-weather").build()
        return client.newCall(request).execute().use { response ->
            if (!response.isSuccessful) throw IOException("Forecast unavailable")
            val bytes = response.body.byteStream().readNBytes(256 * 1024 + 1)
            if (bytes.size > 256 * 1024) throw IOException("Invalid forecast size")
            decode(points, bytes.decodeToString())
        }
    }

    fun decode(points: List<ForecastPoint>, payload: String): Map<ForecastPoint, JsonObject> {
        val data = Json.parseToJsonElement(payload)
        val rows = data as? JsonArray ?: listOf(data)
        require(rows.size == points.size)
        return buildMap {
            rows.forEachIndexed { i, row ->
                val hours = (row as? JsonObject)?.get("hourly") as? JsonObject
                if (hours != null) put(points[i], hours)
            }
        }
    }

    // Same thresholds as app/lib/weather/types/weather_risks.dart. Gusts and rain
    // are measured over the PRECEDING hour. Never bridge a missing time slot.
    fun hazards(hours: JsonObject, whenAt: Instant): List<String> {
        val times = hours["time"] as? JsonArray ?: return emptyList()
        val time = whenAt.epochSecond / 3600 * 3600
        fun index(at: Long) = times.indexOfFirst { (it as? JsonPrimitive)?.longOrNull == at }
        val hour = index(time)
        if (hour < 0) return emptyList()
        val next = index(time + 3600)
        fun read(key: String, i: Int): Double? {
            val value = (hours[key] as? JsonArray)?.getOrNull(i) as? JsonPrimitive
            return value?.doubleOrNull?.takeIf { it.isFinite() }
        }
        val temp = read("temperature_2m", hour)?.takeIf { it in -120.0..100.0 }
        val code = read("weather_code", hour)?.takeIf { it % 1 == 0.0 }?.toInt()
        val gust = read("wind_gusts_10m", next)
        val rain = read("precipitation", next)
        return buildList {
            if (code in setOf(56, 57, 66, 67)) add("pluie verglaçante")
            else if (temp != null && temp <= 2 || code == 48) add("risque de gel")
            if (gust != null && gust >= 60) add("fortes rafales")
            when {
                code in setOf(95, 96, 99) -> add("orage")
                code in setOf(71, 73, 75, 77, 85, 86) -> add("neige")
                code in setOf(65, 82) || rain != null && rain >= 5 -> add("forte pluie")
                code == 45 || code == 48 -> add("brouillard")
            }
        }
    }

    fun message(slots: List<ForecastSlot>, data: Map<ForecastPoint, JsonObject>): String? {
        val warnings = slots.mapNotNull { slot ->
            val risks = data[slot.point]?.let { hazards(it, slot.time) }.orEmpty()
            if (risks.isEmpty()) null else "${slot.label} · ${risks.joinToString(", ")}"
        }
        return if (warnings.isEmpty()) null else warnings.joinToString(". ", postfix = ". Prévisions Open-Meteo.")
    }
}

internal class WeatherWatch(
    private val db: Database,
    private val fetch: (List<ForecastPoint>) -> Map<ForecastPoint, JsonObject> = RideForecast::fetch,
    private val clock: () -> Instant = Instant::now,
) {
    private data class Ride(val id: Int, val start: Instant, val slots: List<ForecastSlot>)
    private data class Cursor(val start: Instant = Instant.EPOCH, val id: Int = 0)
    private var cursor = Cursor()

    // Bound a cycle to 24 rides and two public requests. Don't guess an arrival
    // hour on untimed outings or multi-day trips. Never use a later stage as the start.
    private fun Connection.upcoming(now: Instant, after: Cursor): List<Ride> = prepareStatement("""
        SELECT e.id_event, e.start_date_time, e.end_date_time,
               a.latitude, a.longitude, b.latitude, b.longitude, first_leg.start IS NULL
        FROM events e
        JOIN LATERAL (
            SELECT j.start,j.destination FROM event_journey_steps s
            JOIN journeys j ON j.id_journey=s.journey AND j.association=e.association
            WHERE s.event=e.id_event ORDER BY s.position LIMIT 1
        ) first_leg ON true
        JOIN LATERAL (
            SELECT j."end" FROM event_journey_steps s
            JOIN journeys j ON j.id_journey=s.journey AND j.association=e.association
            WHERE s.event=e.id_event ORDER BY s.position DESC LIMIT 1
        ) last_leg ON true
        LEFT JOIN positions a ON a.id_position=COALESCE(first_leg.start, first_leg.destination)
        LEFT JOIN positions b ON b.id_position=last_leg."end"
        WHERE e.status=2 AND e.start_date_time>? AND e.start_date_time<=?
          AND (a.id_position IS NOT NULL OR (b.id_position IS NOT NULL AND e.end_date_time > e.start_date_time
              AND e.end_date_time <= e.start_date_time + INTERVAL '12 hours'))
          AND EXISTS (
            SELECT 1 FROM event_participations p
            JOIN users u ON u.id_user=p."user" AND u.association=e.association AND u.status=1
            WHERE p.event=e.id_event AND p.is_joined AND NOT EXISTS (
                SELECT 1 FROM notifications n WHERE n."user"=p."user"
                AND n.reminder_key=concat('weather/',e.id_event,'/',floor(extract(epoch FROM e.start_date_time)*1000)::bigint)
            )
          )
        ORDER BY (e.start_date_time, e.id_event) <= (?, ?), e.start_date_time, e.id_event LIMIT 24
    """).use {
        it.setObject(1, LocalDateTime.ofInstant(now, UTC))
        it.setObject(2, LocalDateTime.ofInstant(now.plusSeconds(3 * 3600), UTC))
        it.setObject(3, LocalDateTime.ofInstant(after.start, UTC))
        it.setInt(4, after.id)
        it.executeQuery().use { r ->
            fun ResultSet.point(i: Int): ForecastPoint? {
                val lat = getDouble(i)
                if (wasNull()) return null
                return ForecastPoint.from(lat, getDouble(i + 1))
            }
            buildList {
                while (r.next()) {
                    val start = r.getObject(2, LocalDateTime::class.java).toInstant(UTC)
                    val end = r.getObject(3, LocalDateTime::class.java)?.toInstant(UTC)
                    val slots = buildList {
                        r.point(4)?.let {
                            add(ForecastSlot(it, start, if (r.getBoolean(8)) "Destination à l’heure du départ" else "Départ"))
                        }
                        if (end != null && end > start && end <= start.plusSeconds(12 * 3600)) {
                            r.point(6)?.let { add(ForecastSlot(it, end, "Arrivée")) }
                        }
                    }
                    add(Ride(r.getInt(1), start, slots))
                }
            }
        }
    }

    fun scan() {
        // Continue after the last ride reviewed, then wrap around. A large group
        // of dry departures at the same time must not starve the next club.
        val after = cursor
        val rides = transaction(db) { (connection.connection as Connection).upcoming(clock(), after) }
        cursor = if (rides.size == 24) Cursor(rides.last().start, rides.last().id) else Cursor()
        val points = rides.flatMap { it.slots }.map { it.point }.distinct()
        if (points.isEmpty()) return
        val data = buildMap { for (batch in points.chunked(24)) putAll(fetch(batch)) }
        val alerts = rides.mapNotNull { ride ->
            RideForecast.message(ride.slots, data)?.let { ride to it }
        }.toMap()
        if (alerts.isEmpty()) return

        // Reload the event and confirmed participants after the HTTP call. SQL
        // enforces a single reminder per participant, event and departure across replicas.
        transaction(db) {
            val sql = connection.connection as Connection
            for (ride in sql.upcoming(clock(), after)) {
                val message = alerts[ride] ?: continue
                val at = ride.start.toEpochMilli()
                sql.prepareStatement("""
                    SELECT p."user", e.name FROM events e
                    JOIN event_participations p ON p.event=e.id_event AND p.is_joined
                    JOIN users u ON u.id_user=p."user" AND u.association=e.association AND u.status=1
                    WHERE e.id_event=? AND e.status=2 AND e.start_date_time=?
                    ORDER BY p."user"
                """).use {
                    it.setInt(1, ride.id)
                    it.setObject(2, LocalDateTime.ofInstant(ride.start, UTC))
                    it.executeQuery().use { r ->
                        while (r.next()) {
                            val body = RideReminderNotification(ride.id, r.getString(2), "weather", at, message)
                            sql.insertNotice(r.getInt(1), body, "weather/${ride.id}/$at")
                        }
                    }
                }
            }
        }
    }
}
