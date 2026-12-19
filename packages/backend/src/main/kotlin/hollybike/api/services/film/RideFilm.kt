package hollybike.api.services.film

import hollybike.api.types.event.EEventStatus
import hollybike.api.types.user.EUserStatus
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.security.MessageDigest
import java.sql.Connection
import java.sql.ResultSet
import kotlin.time.Clock
import kotlin.time.Instant

@Serializable
internal data class FilmConsent(val photos: Boolean, val track: Boolean, val credit: Boolean)

@Serializable
internal data class FilmPhoto(val url: String, val lon: Double?, val lat: Double?)

@Serializable
internal data class FilmReel(
    val title: String, val start: Long, val participants: Int,
    val routes: List<String>, val photos: List<FilmPhoto>, val tracks: List<String>,
    val credits: List<String>, val consent: FilmConsent, val publicPhotos: Boolean,
    val revision: String = "",
) {
    // A rotating storage signature must not invalidate an otherwise identical cut.
    fun signed(sign: (String) -> String): FilmReel {
        val hash = MessageDigest.getInstance("SHA-256").digest(Json.encodeToString(this).toByteArray())
        return copy(
            routes = routes.map(sign), photos = photos.map { it.copy(url = sign(it.url)) },
            tracks = tracks.map(sign), revision = hash.toHexString(),
        )
    }
}

internal class FilmDenied : RuntimeException()

internal class FilmStore(private val db: Database) {
    fun reel(event: Int, user: Int, edit: FilmConsent?): FilmReel = transaction(db) {
        val sql = connection.connection as Connection
        val lock = if (edit == null) "" else " FOR UPDATE OF p"
        val current = sql.prepareStatement("""
            SELECT p.id_participation, e.name, e.status, e.start_date_time, e.end_date_time,
                   p.is_images_public, p.film_photos, p.film_track, p.film_credit
            FROM event_participations p
            JOIN events e ON p.event = e.id_event
            JOIN users u ON u.id_user = p."user" AND u.association = e.association
            WHERE p.event = ? AND p.is_joined AND u.id_user = ? AND u.status = ?
        """.trimIndent() + lock).use { stmt ->
            stmt.setInt(1, event)
            stmt.setInt(2, user)
            stmt.setInt(3, EUserStatus.Enabled.value)
            stmt.executeQuery().use { rs ->
                if (!rs.next()) throw FilmDenied()
                val start = Instant.fromEpochMilliseconds(rs.getTimestamp(4).time)
                val end = rs.getTimestamp(5)?.let { Instant.fromEpochMilliseconds(it.time) }
                val status = EEventStatus.at(EEventStatus[rs.getInt(3)], start, end, Clock.System.now())
                if (status != EEventStatus.Finished) throw FilmDenied()
                val public = rs.getBoolean(6)
                val consent = edit ?: FilmConsent(rs.getBoolean(7) && public, rs.getBoolean(8), rs.getBoolean(9))
                if (edit != null) {
                    if (edit.photos && !public) throw FilmDenied()
                    sql.prepareStatement("""
                        UPDATE event_participations SET film_photos = ?, film_track = ?, film_credit = ?
                        WHERE id_participation = ?
                    """).use {
                        it.setBoolean(1, edit.photos)
                        it.setBoolean(2, edit.track)
                        it.setBoolean(3, edit.credit)
                        it.setInt(4, rs.getInt(1))
                        check(it.executeUpdate() == 1)
                    }
                }
                FilmReel(rs.getString(2), start.toEpochMilliseconds(), 0, emptyList(), emptyList(),
                    emptyList(), emptyList(), consent, public)
            }
        }

        fun <T> rows(query: String, read: (ResultSet) -> T): List<T> =
            sql.prepareStatement(query).use { stmt ->
                stmt.setInt(1, event)
                stmt.executeQuery().use { rs -> buildList { while (rs.next()) add(read(rs)) } }
            }
        val members = """
            FROM event_participations p
            JOIN events e ON e.id_event = p.event AND p.event = ? AND p.is_joined
            JOIN users u ON u.id_user = p."user" AND u.association = e.association
                         AND u.status = ${EUserStatus.Enabled.value}
        """
        val names = rows("""
            SELECT CASE WHEN p.film_credit THEN u.username END $members ORDER BY u.username, u.id_user
        """) { it.getString(1) }
        val routes = rows("""
            SELECT j.file FROM event_journey_steps s
            JOIN events e ON e.id_event = s.event
            JOIN journeys j ON j.id_journey = s.journey AND j.association = e.association
            WHERE s.event = ? AND j.file IS NOT NULL ORDER BY s.position, s.id_event_journey_step
        """) { it.getString(1) }
        val photos = rows("""
            SELECT i.path, l.longitude, l.latitude $members
            JOIN event_images i ON i.event = p.event AND i.owner = u.id_user
            LEFT JOIN positions l ON l.id_position = i.position
            WHERE p.film_photos AND p.is_images_public
            ORDER BY coalesce(i.taken_date_time, i.upload_date_time), i.id_event_image
        """) { FilmPhoto(it.getString(1), it.getObject(2) as Double?, it.getObject(3) as Double?) }
        // Only finalized, still-linked recordings owned by this member, never live samples.
        val tracks = rows("""
            SELECT j.journey $members
            JOIN users_journeys j ON j.event = p.event AND j."user" = u.id_user
            WHERE p.film_track AND (j.id_user_journey = p.journey OR EXISTS (
                SELECT 1 FROM event_participation_step_journeys s
                JOIN event_journey_steps t ON t.id_event_journey_step = s.event_journey_step
                WHERE s.event_participation = p.id_participation AND s.journey = j.id_user_journey
                  AND t.event = p.event AND t.id_event_journey_step = j.event_journey_step
            ))
            ORDER BY j.id_user_journey
        """) { it.getString(1) }
        current.copy(participants = names.size, credits = names.filterNotNull(), routes = routes,
            photos = photos, tracks = tracks)
    }
}
