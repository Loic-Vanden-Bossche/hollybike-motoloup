package hollybike.api.services.group

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.sql.Connection

@Serializable
internal data class RidePost(
    val id: Int, val author: Int, val name: String, val at: Long, val version: Int,
    val text: String, val pace: String?, val announcement: Boolean, val pinned: Boolean, val required: Boolean,
    val confirmed: List<Int>, val likes: List<Int>, val options: List<String>, val votes: List<Int>, val choice: Int?,
    val branch: Int? = null,
)

internal class RidePosts(private val sql: Connection, private val session: RideSession) {
    private val group = session.group
    private val caller = session.caller
    private val byParticipation = group.members.associateBy { session.participants.getValue(it.id) }

    private data class Reaction(val member: RideMember, val liked: Boolean, val confirmed: Boolean, val choice: Int?)

    private fun reactions(id: Int?): Map<Int, List<Reaction>> = sql.prepareStatement("""
        SELECT r.post, r.participation, r.liked, r.confirmed, r.choice FROM ride_reactions r
        JOIN ride_posts p ON p.id=r.post WHERE p.event=? AND (p.pace IS NULL OR p.pace=? OR ?)
          AND (p.departure IS NULL OR p.departure=? OR ?)
    """ + if (id == null) " ORDER BY r.participation" else " AND p.id=?").use {
        it.setInt(1, session.event)
        it.setString(2, caller.pace)
        it.setBoolean(3, caller.organizer)
        it.setObject(4, caller.branch)
        it.setBoolean(5, caller.organizer)
        if (id != null) it.setInt(6, id)
        it.executeQuery().use { rows ->
            val reactions = mutableMapOf<Int, MutableList<Reaction>>()
            while (rows.next()) {
                val member = byParticipation[rows.getInt(2)] ?: continue
                reactions.getOrPut(rows.getInt(1)) { mutableListOf() }.add(
                    Reaction(member, rows.getBoolean(3), rows.getBoolean(4), rows.getObject(5) as Int?)
                )
            }
            reactions
        }
    }

    fun list(id: Int? = null): List<RidePost> {
        val replies = reactions(id)
        return sql.prepareStatement("""
            SELECT p.id, p.author, u.username, p.posted_at, p.version, p.body, p.pace,
                   p.announcement, p.pinned, p.required, p.options, p.departure
            FROM ride_posts p JOIN users u ON u.id_user=p.author
            WHERE p.event=? AND (p.pace IS NULL OR p.pace=? OR ?)
              AND (p.departure IS NULL OR p.departure=? OR ?)
        """ + if (id == null) " ORDER BY p.pinned DESC, p.id DESC" else " AND p.id=?").use {
            it.setInt(1, session.event)
            it.setString(2, caller.pace)
            it.setBoolean(3, caller.organizer)
            it.setObject(4, caller.branch)
            it.setBoolean(5, caller.organizer)
            if (id != null) it.setInt(6, id)
            it.executeQuery().use { rows -> buildList {
                while (rows.next()) {
                    val post = rows.getInt(1)
                    val pace = rows.getString(7)
                    val branch = rows.getObject(12) as Int?
                    val audience = replies[post].orEmpty().filter {
                        (pace == null || it.member.pace == pace) && (branch == null || it.member.branch == branch)
                    }
                    val options = Json.decodeFromString<List<String>>(rows.getString(11))
                    val votes = MutableList(options.size) { 0 }
                    for (reply in audience) reply.choice?.let { votes[it]++ }
                    add(RidePost(
                        post, rows.getInt(2), rows.getString(3), rows.getLong(4), rows.getInt(5),
                        rows.getString(6), pace, rows.getBoolean(8), rows.getBoolean(9), rows.getBoolean(10),
                        audience.filter { it.confirmed && (caller.organizer || it.member.id == caller.id) }.map { it.member.id },
                        audience.filter { it.liked }.map { it.member.id }, options, votes,
                        audience.find { it.member.id == caller.id }?.choice, branch,
                    ))
                }
            } }
        }
    }

    private fun notify(pace: String?, branch: Int?, announcement: Boolean, exclude: Set<Int> = emptySet()) {
        val recipients = session.recipients(pace, exclude) {
            (branch == null || it.branch == branch) && (it.id != session.coordination.volunteer || it.branch != null)
        }
        notifyBoard(sql, session.event, recipients, if (announcement) "announcement" else "post")
    }

    private fun create(change: BoardChange) {
        val options = change.optionsForPost(caller.organizer)
        if (change.branch != null && session.coordination.branches.none { it.id == change.branch }) throw GroupConflict()
        sql.prepareStatement("""
            INSERT INTO ride_posts(event, author, posted_at, body, pace, announcement, pinned, required, options, departure)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """).use {
            it.setInt(1, session.event)
            it.setInt(2, caller.id)
            it.setLong(3, group.now)
            it.setString(4, change.body())
            it.setString(5, change.pace)
            it.setBoolean(6, change.announcement)
            it.setBoolean(7, change.pinned)
            it.setBoolean(8, change.required)
            it.setString(9, Json.encodeToString(options))
            it.setObject(10, change.branch)
            it.executeUpdate()
        }
        notify(change.pace, change.branch, change.announcement)
    }

    fun applyChange(change: BoardChange) {
        if (change.action == "post") return create(change)
        val post = list(requireNotNull(change.id)).singleOrNull() ?: throw GroupConflict()
        if (post.version != requireNotNull(change.version)) throw GroupConflict()
        when (change.action) {
            "delete" -> {
                if (!caller.organizer && caller.id != post.author) throw GroupDenied()
                sql.prepareStatement("DELETE FROM ride_posts WHERE id=?").use {
                    it.setInt(1, post.id)
                    it.executeUpdate()
                }
            }
            "pin" -> {
                if (!caller.organizer) throw GroupDenied()
                sql.prepareStatement("UPDATE ride_posts SET pinned=? WHERE id=?").use {
                    it.setBoolean(1, requireNotNull(change.value))
                    it.setInt(2, post.id)
                    it.executeUpdate()
                }
            }
            "edit" -> {
                if (caller.id != post.author || (!caller.organizer && (post.announcement || post.pace != null))) {
                    throw GroupDenied()
                }
                val text = change.body()
                if (text == post.text) return
                sql.prepareStatement("UPDATE ride_posts SET body=?, version=version+1, reminded_at=NULL, edited_at=? WHERE id=?").use {
                    it.setString(1, text)
                    it.setLong(2, group.now)
                    it.setInt(3, post.id)
                    it.executeUpdate()
                }
                sql.prepareStatement("UPDATE ride_reactions SET confirmed=false WHERE post=? AND confirmed").use {
                    it.setInt(1, post.id)
                    it.executeUpdate()
                }
                notify(post.pace, post.branch, post.announcement)
            }
            "remind" -> {
                if (!caller.organizer) throw GroupDenied()
                require(post.required)
                sql.prepareStatement("""
                    UPDATE ride_posts SET reminded_at=? WHERE id=? AND (reminded_at IS NULL OR reminded_at<=?)
                """).use {
                    it.setLong(1, group.now)
                    it.setInt(2, post.id)
                    it.setLong(3, group.now - 15 * 60_000L)
                    if (it.executeUpdate() == 0) throw GroupConflict()
                }
                notify(post.pace, post.branch, true, post.confirmed.toSet() + post.author)
            }
            "like", "vote", "confirm" -> react(change, post)
            else -> throw IllegalArgumentException()
        }
    }

    private fun react(change: BoardChange, post: RidePost) {
        if (post.pace != null && caller.pace != post.pace) throw GroupDenied()
        if (post.branch != null && caller.branch != post.branch) throw GroupDenied()
        val (field, value) = when (change.action) {
            "like" -> "liked" to requireNotNull(change.value)
            "confirm" -> {
                if (caller.id == post.author) throw GroupDenied()
                require(post.required)
                "confirmed" to true
            }
            "vote" -> {
                val choice = requireNotNull(change.choice)
                require(post.options.isNotEmpty() && (choice == -1 || choice in post.options.indices))
                "choice" to choice.takeIf { it >= 0 }
            }
            else -> throw IllegalArgumentException()
        }
        sql.ensureRideMember(session.participation)
        sql.prepareStatement("""
            INSERT INTO ride_reactions(post, participation, $field) VALUES (?, ?, ?)
            ON CONFLICT (post, participation) DO UPDATE SET $field=excluded.$field
        """).use {
            it.setInt(1, post.id)
            it.setInt(2, session.participation)
            it.setObject(3, value)
            it.executeUpdate()
        }
    }
}
