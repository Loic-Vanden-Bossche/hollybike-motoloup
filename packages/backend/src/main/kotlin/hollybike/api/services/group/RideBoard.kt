package hollybike.api.services.group

import hollybike.api.types.event.EEventStatus
import kotlinx.serialization.Serializable
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection

@Serializable
internal data class RideBoard(
    val group: RideGroup, val muted: Boolean, val posts: List<RidePost>,
    val steps: List<BoardStep>, val stops: List<RideStop>, val incidents: List<RideIncident>,
)

@Serializable
internal data class BoardChange(
    val action: String,
    val id: Int? = null,
    val version: Int? = null,
    val text: String? = null,
    val pace: String? = null,
    val announcement: Boolean = false,
    val required: Boolean = false,
    val pinned: Boolean = false,
    val options: List<String> = emptyList(),
    val value: Boolean? = null,
    val choice: Int? = null,
    val step: Int? = null,
    val state: String? = null,
    val target: Int? = null,
    val kind: String? = null,
    val lat: Double? = null,
    val lon: Double? = null,
) {
    fun body() = requireNotNull(text).trim().also {
        require(it.length in 1..1000 && it.none { c -> c.isISOControl() && c !in "\r\n\t" })
    }

    fun optionsForPost(organizer: Boolean): List<String> {
        if (!organizer && (pace != null || announcement || required || pinned)) throw GroupDenied()
        require(announcement || !required)
        require(pace == null || pace in setOf("main", "easy", "steady", "brisk"))
        require(options.isEmpty() || options.size in 2..5)
        val labels = options.map { it.trim() }
        require(labels.all { it.length in 1..80 && it.none(Char::isISOControl) })
        require(labels.distinctBy { it.lowercase() }.size == labels.size)
        return labels
    }
}

internal class RideBoardStore(private val db: Database) {
    fun board(event: Int, user: Int, change: BoardChange?): RideBoard = transaction(db) {
        val sql = connection.connection as Connection
        // Reads must see a consistent audience, post version and set of confirmations.
        if (change == null) sql.createStatement().use {
            it.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY")
        }
        val session = sql.rideSession(event, user, change != null)
        if (session.group.phase !in setOf(EEventStatus.Scheduled, EEventStatus.Now)) throw GroupDenied()
        var group = session.group
        val incidents = RideIncidents(sql, session)
        val posts = RidePosts(sql, session)
        val stops = RollCall(sql, session)
        var muted = user in session.muted
        when (change?.action) {
            null -> Unit
            "mute" -> {
                muted = requireNotNull(change.value)
                sql.prepareStatement("""
                    INSERT INTO event_ride_members(participation, board_muted) VALUES (?, ?)
                    ON CONFLICT (participation) DO UPDATE SET board_muted=excluded.board_muted
                """).use {
                    it.setInt(1, session.participation)
                    it.setBoolean(2, muted)
                    it.executeUpdate()
                }
            }
            "startStop", "endStop", "mark" -> stops.applyChange(change)
            "incident", "take", "release", "fixed", "closeIncident" -> group = incidents.applyChange(change)
            else -> posts.applyChange(change)
        }
        RideBoard(group, muted, posts.list(), stops.steps(), stops.list(), incidents.list())
    }
}
