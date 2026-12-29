package hollybike.api.services.polls

import hollybike.api.repository.User
import hollybike.api.services.EventService
import hollybike.api.services.club.exists
import hollybike.api.services.club.write
import hollybike.api.types.association.EAssociationsStatus
import hollybike.api.types.user.EUserStatus
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import kotlin.time.Clock
import kotlin.time.Instant

internal class PollStore(private val db: Database, private val events: EventService) {
    private fun Connection.club(user: Int) = prepareStatement("""
        SELECT u.association FROM users u JOIN associations a ON a.id_association=u.association
        WHERE u.id_user=? AND u.status=? AND a.status=? FOR SHARE OF u,a
    """).use {
        it.setInt(1, user)
        it.setInt(2, EUserStatus.Enabled.value)
        it.setInt(3, EAssociationsStatus.Enabled.value)
        it.executeQuery().use { r -> if (r.next()) r.getInt(1) else throw PollDenied() }
    }

    fun list(user: Int): List<PollSummary> = transaction(db) {
        val sql = connection.connection as Connection
        val club = sql.club(user)
        sql.prepareStatement("""
            SELECT p.id,p.question,u.username,p.author,
                   p.final_tally IS NULL AND p.last_start > ? AS active,
                   v.member IS NOT NULL, p.selected IS NOT NULL
            FROM ride_polls p JOIN users u ON u.id_user=p.author AND u.association=p.association
            LEFT JOIN ride_poll_answers v ON v.poll=p.id AND v.member=?
            WHERE p.association=? AND u.status=? ORDER BY active DESC,p.id DESC
        """).use {
            it.setLong(1, Clock.System.now().toEpochMilliseconds())
            it.setInt(2, user)
            it.setInt(3, club)
            it.setInt(4, EUserStatus.Enabled.value)
            it.executeQuery().use { r ->
                buildList {
                    while (r.next()) {
                        val question = Json.decodeFromString<PollQuestion>(r.getString(2))
                        add(PollSummary(r.getInt(1), question.title, r.getString(3), r.getInt(4) == user,
                            r.getBoolean(5), r.getBoolean(6), r.getBoolean(7), question.slots.size, question.rides.size))
                    }
                }
            }
        }
    }

    fun create(user: Int, question: PollQuestion): PollView = transaction(db) {
        val sql = connection.connection as Connection
        val club = sql.club(user)
        question.validate(Clock.System.now().toEpochMilliseconds())
        val id = sql.prepareStatement("""
            INSERT INTO ride_polls(association,author,question,last_start) VALUES (?,?,?,?) RETURNING id
        """).use {
            it.setInt(1, club)
            it.setInt(2, user)
            it.setString(3, Json.encodeToString(question))
            it.setLong(4, question.slots.maxOf { slot -> slot.start })
            it.executeQuery().use { r -> r.next(); r.getInt(1) }
        }
        sql.view(club, user, id, null)
    }

    fun poll(user: Int, id: Int, change: PollChange? = null): PollView = transaction(db) {
        val sql = connection.connection as Connection
        sql.view(sql.club(user), user, id, change)
    }

    private fun Connection.answers(club: Int, id: Int) = prepareStatement("""
        SELECT a.member,a.answer FROM ride_poll_answers a JOIN users u ON u.id_user=a.member
        WHERE a.poll=? AND u.association=? AND u.status=?
    """).use {
        it.setInt(1, id)
        it.setInt(2, club)
        it.setInt(3, EUserStatus.Enabled.value)
        it.executeQuery().use { r ->
            buildMap { while (r.next()) put(r.getInt(1), Json.decodeFromString<PollAnswer>(r.getString(2))) }
        }
    }

    private fun Connection.view(club: Int, user: Int, id: Int, change: PollChange?): PollView {
        // Serialize answers with finalization, including the first response.
        val lock = if (change == null) " FOR SHARE OF p" else " FOR UPDATE OF p"
        val question: PollQuestion
        val author: String
        val manager: Boolean
        var revision: Int
        var selected: Int?
        var event: Int?
        var final: PollTally?
        prepareStatement("""
            SELECT p.author,u.username,p.question,p.revision,p.selected,p.event,p.final_tally
            FROM ride_polls p JOIN users u ON u.id_user=p.author AND u.association=p.association
            WHERE p.id=? AND p.association=? AND u.status=?
        """.trimIndent() + lock).use {
            it.setInt(1, id)
            it.setInt(2, club)
            it.setInt(3, EUserStatus.Enabled.value)
            it.executeQuery().use { r ->
                if (!r.next()) throw PollDenied()
                manager = r.getInt(1) == user
                author = r.getString(2)
                question = Json.decodeFromString(r.getString(3))
                revision = r.getInt(4)
                selected = r.getObject(5) as Int?
                event = r.getObject(6) as Int?
                final = r.getString(7)?.let { text -> Json.decodeFromString<PollTally>(text) }
            }
        }
        val now = Clock.System.now().toEpochMilliseconds()
        val future = question.slots.any { it.start > now }
        if (change?.action == "unsubscribe") {
            write("DELETE FROM ride_poll_alerts WHERE poll=? AND member=?", id, user)
        } else if (change != null) {
            val closing = change.action == "draft" || change.action == "close"
            if (closing && !manager) throw PollDenied()
            if (final != null || closing && change.revision != revision) throw PollConflict()
            if (!future && change.action !in setOf("withdraw", "close")) throw PollConflict()
            when (change.action) {
                "vote" -> {
                    val vote = requireNotNull(change.answer)
                    question.validate(vote, now)
                    prepareStatement("""
                        INSERT INTO ride_poll_answers(poll,member,answer) VALUES(?,?,?)
                        ON CONFLICT(poll,member) DO UPDATE SET answer=EXCLUDED.answer
                    """).use {
                        it.setInt(1, id)
                        it.setInt(2, user)
                        it.setString(3, Json.encodeToString(vote))
                        it.executeUpdate()
                    }
                }
                "withdraw" -> prepareStatement("DELETE FROM ride_poll_answers WHERE poll=? AND member=?").use {
                    it.setInt(1, id)
                    it.setInt(2, user)
                    it.executeUpdate()
                }
                "draft", "close" -> {
                    val tally = question.tally(answers(club, id).values)
                    if (change.action == "draft") {
                        val score = requireNotNull(tally.scores.find { it.id == change.selected && it.people > 0 })
                        if (question.slot(score.id).start <= now) throw PollConflict()
                        selected = score.id
                        event = draft(user, question, score)
                    }
                    // Keep the aggregate, never a permanent history of individual budgets.
                    final = tally
                    prepareStatement("DELETE FROM ride_poll_answers WHERE poll=?").use {
                        it.setInt(1, id)
                        it.executeUpdate()
                    }
                }
                else -> throw IllegalArgumentException()
            }
            when (change.action) {
                "vote", "withdraw" -> {
                    write("DELETE FROM ride_poll_alerts WHERE poll=? AND member=?", id, user)
                    if (change.action == "vote" && change.notify) {
                        for (choice in requireNotNull(change.answer).picks) {
                            write("INSERT INTO ride_poll_alerts(poll,member,choice) VALUES(?,?,?)", id, user, choice)
                        }
                    }
                }
                "draft", "close" -> write(
                    "DELETE FROM ride_poll_alerts WHERE poll=? AND choice IS DISTINCT FROM ?", id, selected,
                )
            }
            revision++
            prepareStatement("UPDATE ride_polls SET revision=?,selected=?,event=?,final_tally=? WHERE id=?").use {
                it.setInt(1, revision)
                it.setObject(2, selected)
                it.setObject(3, event)
                it.setString(4, final?.let { tally -> Json.encodeToString(tally) })
                it.setInt(5, id)
                it.executeUpdate()
            }
        }
        val votes = if (final == null) answers(club, id) else emptyMap()
        val tally = final ?: question.tally(votes.values)
        val open = future && final == null
        val recommended = if (open) tally.scores.firstOrNull {
            it.people > 0 && question.slot(it.id).start > now
        }?.id else null
        return PollView(id, question, author, manager, revision, now, open, votes[user], tally,
            recommended, selected, event.takeIf { manager },
            exists("SELECT 1 FROM ride_poll_alerts WHERE poll=? AND member=?", id, user))
    }

    private fun draft(owner: Int, question: PollQuestion, score: PollScore): Int {
        val caller = User[owner]
        val slot = question.slot(score.id)
        val ride = question.ride(score.id)
        val budget = ride.cost.toLong() * score.people
        require(budget <= Int.MAX_VALUE)
        fun count(n: Int, label: String) = "$n $label" + if (n > 1) "s" else ""
        val description = listOf(
            "${ride.destination.trim()} · ${ride.label()} · ${ride.price()} par personne",
            "Prévision du sondage · ${count(score.members, "pilote")}, ${count(score.guests, "passager")}",
            question.note.trim(),
        ).filter { it.isNotBlank() }.joinToString("\n")
        // Reuse event validation and organizer creation in the same DB transaction.
        val event = events.createEvent(caller, question.title.trim(), description,
            Instant.fromEpochMilliseconds(slot.start), Instant.fromEpochMilliseconds(slot.finish),
            caller.association).getOrThrow()
        event.budget = budget.toInt()
        return event.id.value
    }
}
