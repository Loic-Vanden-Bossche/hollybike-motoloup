package hollybike.api.services.journey

import hollybike.api.json
import hollybike.api.types.association.EAssociationsStatus
import hollybike.api.types.journey.Feature
import hollybike.api.types.journey.GeoJson
import hollybike.api.types.user.EUserStatus
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection

@Serializable
internal data class RideSummary(
    val id: Int, val name: String, val mine: Boolean, val distance: Double?, val seconds: Long?,
    val gain: Double?, val summit: Double?, val road: RoadProfile?,
)

internal fun Connection.saveProfile(id: Int, path: String, profile: RoadProfile) {
    prepareStatement("""
        UPDATE users_journeys SET road_profile=? WHERE id_user_journey=? AND journey=? AND road_profile IS NULL
    """).use {
        it.setString(1, Json.encodeToString(profile))
        it.setInt(2, id)
        it.setString(3, path)
        it.executeUpdate()
    }
}

internal class JourneyDebrief(private val db: Database, private val fetch: suspend (String) -> ByteArray?) {
    private val reads = Semaphore(2)
    private data class Entry(val summary: RideSummary, val path: String, val linked: Boolean)

    // The target must still be the finished ride attached to this participation.
    // A detached recording is visible only to its owner and has no comparison group.
    private fun group(viewer: Int, id: Int): List<Entry> = transaction(db) {
        val sql = connection.connection as Connection
        sql.prepareStatement("""
            SELECT j.id_user_journey, u.username, u.id_user = v.id_user, j.total_distance,
                   j.total_time, j.total_elevation_gain, j.max_elevation, j.road_profile, j.journey,
                   me.id_participation IS NOT NULL AND
                   ((j.event_journey_step IS NULL AND p.journey=j.id_user_journey) OR
                    (s.id_event_journey_step IS NOT NULL AND sj.journey=j.id_user_journey)) AS linked
            FROM users_journeys t
            JOIN users_journeys j ON j.id_user_journey=t.id_user_journey OR
                (j.event=t.event AND j.event_journey_step IS NOT DISTINCT FROM t.event_journey_step)
            JOIN users u ON u.id_user=j."user" AND u.status=?
            JOIN associations a ON a.id_association=u.association AND a.status=?
            JOIN users v ON v.id_user=? AND v.association=u.association AND v.status=u.status
            LEFT JOIN events e ON e.id_event=j.event AND e.association=u.association
            LEFT JOIN event_participations me ON me.event=e.id_event AND me."user"=v.id_user AND me.is_joined
            LEFT JOIN event_participations p ON p.event=e.id_event AND p."user"=u.id_user AND p.is_joined
            LEFT JOIN event_journey_steps s ON s.id_event_journey_step=j.event_journey_step AND s.event=e.id_event
            LEFT JOIN event_participation_step_journeys sj
                ON sj.event_participation=p.id_participation AND sj.event_journey_step=s.id_event_journey_step
            WHERE t.id_user_journey=? ORDER BY j.id_user_journey=t.id_user_journey DESC, u.username, j.id_user_journey
        """).use {
            it.setInt(1, EUserStatus.Enabled.value)
            it.setInt(2, EAssociationsStatus.Enabled.value)
            it.setInt(3, viewer)
            it.setInt(4, id)
            it.executeQuery().use { r ->
                fun value(i: Int) = (r.getObject(i) as? Number)?.toDouble()?.takeIf { it.isFinite() }
                val rows = buildList {
                    while (r.next()) {
                        val road = r.getString(8)?.let { text -> Json.decodeFromString<RoadProfile>(text) }
                        add(Entry(RideSummary(r.getInt(1), r.getString(2), r.getBoolean(3), value(4),
                            value(5)?.toLong(), value(6), value(7), road), r.getString(9), r.getBoolean(10)))
                    }
                }
                val target = rows.firstOrNull { it.summary.id == id } ?: return@transaction emptyList()
                if (target.linked) rows.filter { it.linked }
                else if (target.summary.mine) listOf(target) else emptyList()
            }
        }
    }

    suspend fun read(viewer: Int, id: Int): List<RideSummary> = withContext(Dispatchers.IO) {
        val entries = group(viewer, id)
        val missing = entries.filter { it.summary.road == null }
            .sortedBy { when {
                it.summary.id == id -> 0
                it.summary.mine -> 1
                else -> 2
            } }
        if (missing.isEmpty()) return@withContext entries.map { it.summary }
        // Older recordings: bound storage work and never keep a transaction open while downloading.
        // On a missing/corrupt file the existing distance, elevation and time remain usable.
        withTimeoutOrNull(4000) {
            for (entry in missing.take(16)) {
                val road = reads.withPermit {
                    try {
                        val bytes = fetch(entry.path) ?: return@withPermit null
                        if (bytes.size > 24 * 1024 * 1024) return@withPermit null
                        (json.decodeFromString<GeoJson>(bytes.decodeToString()) as? Feature)?.roadProfile()
                    } catch (e: CancellationException) {
                        throw e
                    } catch (_: Exception) {
                        null
                    }
                } ?: continue
                transaction(db) {
                    (connection.connection as Connection).saveProfile(entry.summary.id, entry.path, road)
                }
            }
        }
        // Recheck the membership and the current step links after storage I/O.
        group(viewer, id).map { it.summary }
    }
}
