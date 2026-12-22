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

// Owners refer to the index in credits, not to an account identifier.
@Serializable
internal data class FilmPhoto(val url: String, val lon: Double?, val lat: Double?, val owner: Int)

@Serializable
internal data class FilmReel(
    val title: String, val start: Long, val cover: String?,
    val participants: Int, val credits: List<String>, val avatars: List<String?>,
    val routes: List<String>, val stages: List<String>, val photos: List<FilmPhoto>,
    val tracks: List<String>, val trackOwners: List<Int>,
    val revision: String = "",
) {
    // A rotating storage signature must not invalidate an otherwise identical cut.
    fun signed(sign: (String) -> String): FilmReel {
        val hash = MessageDigest.getInstance("SHA-256").digest(Json.encodeToString(this).toByteArray())
        return copy(
            cover = cover?.let(sign), avatars = avatars.map { it?.let(sign) },
            routes = routes.map(sign), photos = photos.map { it.copy(url = sign(it.url)) },
            tracks = tracks.map(sign), revision = hash.toHexString(),
        )
    }
}

internal class FilmDenied : RuntimeException()

internal class FilmStore(private val db: Database) {
    fun reel(event: Int, user: Int): FilmReel = transaction(db) {
        val sql = connection.connection as Connection
        // Keep the roster and media in the same snapshot even when a member leaves mid-request.
        sql.createStatement().use { it.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY") }
        val members = """
            FROM event_participations p
            JOIN events e ON e.id_event = p.event AND p.event = ? AND p.is_joined
            JOIN users u ON u.id_user = p."user" AND u.association = e.association
                         AND u.status = ${EUserStatus.Enabled.value}
        """
        val (title, date, cover) = sql.prepareStatement("""
            SELECT e.name, e.start_date_time, e.end_date_time, e.status, e.image
            $members WHERE u.id_user = ?
        """).use { stmt ->
            stmt.setInt(1, event)
            stmt.setInt(2, user)
            stmt.executeQuery().use { rs ->
                if (!rs.next()) throw FilmDenied()
                val start = Instant.fromEpochMilliseconds(rs.getTimestamp(2).time)
                val end = rs.getTimestamp(3)?.let { Instant.fromEpochMilliseconds(it.time) }
                val status = EEventStatus.at(EEventStatus[rs.getInt(4)], start, end, Clock.System.now())
                if (status != EEventStatus.Finished) throw FilmDenied()
                Triple(rs.getString(1), start.toEpochMilliseconds(), rs.getString(5))
            }
        }

        fun <T> rows(query: String, read: (ResultSet) -> T): List<T> =
            sql.prepareStatement(query).use { stmt ->
                stmt.setInt(1, event)
                stmt.executeQuery().use { rs -> buildList { while (rs.next()) add(read(rs)) } }
            }

        val people = rows("""
            SELECT u.id_user, u.username, u.profile_picture $members ORDER BY u.username, u.id_user
        """) { Triple(it.getInt(1), it.getString(2), it.getString(3)) }
        val cast = people.withIndex().associate { it.value.first to it.index }
        val routes = rows("""
            SELECT j.file, coalesce(nullif(trim(s.name), ''), j.name) FROM event_journey_steps s
            JOIN events e ON e.id_event = s.event
            JOIN journeys j ON j.id_journey = s.journey AND j.association = e.association
            WHERE s.event = ? AND j.file IS NOT NULL ORDER BY s.position, s.id_event_journey_step
        """) { it.getString(1) to it.getString(2) }
        // Like immersion, both gallery visibility levels include joined participants.
        val photos = rows("""
            SELECT i.path, l.longitude, l.latitude, i.owner $members
            JOIN event_images i ON i.event = p.event AND i.owner = u.id_user
            LEFT JOIN positions l ON l.id_position = i.position
            ORDER BY coalesce(i.taken_date_time, i.upload_date_time), i.id_event_image
        """) { FilmPhoto(it.getString(1), it.getObject(2) as Double?, it.getObject(3) as Double?, cast.getValue(it.getInt(4))) }
        // Only finalized, still-linked recordings owned by this member, never live samples.
        val tracks = rows("""
            SELECT j.journey, u.id_user $members
            JOIN users_journeys j ON j.event = p.event AND j."user" = u.id_user
            WHERE j.id_user_journey = p.journey OR EXISTS (
                SELECT 1 FROM event_participation_step_journeys s
                JOIN event_journey_steps t ON t.id_event_journey_step = s.event_journey_step
                WHERE s.event_participation = p.id_participation AND s.journey = j.id_user_journey
                  AND t.event = p.event AND t.id_event_journey_step = j.event_journey_step
            )
            ORDER BY j.id_user_journey
        """) { it.getString(1) to cast.getValue(it.getInt(2)) }
        FilmReel(title, date, cover, people.size, people.map { it.second }, people.map { it.third },
            routes.map { it.first }, routes.map { it.second }, photos, tracks.map { it.first }, tracks.map { it.second })
    }
}
