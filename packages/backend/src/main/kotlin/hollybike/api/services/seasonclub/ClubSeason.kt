package hollybike.api.services.seasonclub

import hollybike.api.services.group.GroupConflict
import hollybike.api.services.group.GroupDenied
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.event.activities
import hollybike.api.types.event.participation.EEventRole
import hollybike.api.types.user.EUserScope
import hollybike.api.types.user.EUserStatus
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.sql.Connection
import java.sql.ResultSet
import java.text.Normalizer
import kotlin.time.Clock
import kotlin.time.Instant

@Serializable
internal data class Option(val name: String, val activity: String, val minutes: Int, val gear: String, val meeting: String)

@Serializable
internal data class ClubChange(
    val action: String, val event: Int? = null, val revision: Int? = null, val title: String = "",
    val options: List<Option> = emptyList(), val choice: Int? = null, val seconds: Int? = null,
    val id: Int? = null, val label: String = "", val activity: String = "", val target: Int = 0,
    val key: String = "", val allowed: Boolean? = null,
)

@Serializable
internal data class Attendee(val name: String, val choice: Int, val seconds: Int?)

@Serializable
internal data class Training(
    val title: String, val revision: Int, val options: List<Option>, val choice: Int?,
    val seconds: Int?, val members: List<Attendee>,
)

@Serializable
internal data class ClubEvent(
    val id: Int, val name: String, val start: Long, val phase: String, val activity: String,
    val manager: Boolean, val session: Training?,
)

@Serializable
internal data class Challenge(
    val id: Int, val title: String, val activity: String, val target: Int,
    val progress: Int, val items: List<String>, val mine: List<String>, val badge: Boolean,
)

@Serializable
internal data class Board(val admin: Boolean, val events: List<ClubEvent>, val challenges: List<Challenge>, val assets: List<Asset>)

internal fun String.valid(limit: Int) = isNotBlank() && length <= limit && none(Char::isISOControl)

internal fun String.normalized() = Normalizer.normalize(trim().lowercase(), Normalizer.Form.NFD)
    .replace(Regex("\\p{M}+"), "").replace(Regex("\\s+"), " ")

internal class SeasonRoom(val db: Connection, val user: Int, val sign: (String) -> String) {
    fun <T> query(sql: String, vararg args: Any?, read: (ResultSet) -> T): List<T> =
        db.prepareStatement(sql).use { stmt ->
            args.forEachIndexed { index, value -> stmt.setObject(index + 1, value) }
            stmt.executeQuery().use { r -> buildList { while (r.next()) add(read(r)) } }
        }

    fun update(sql: String, vararg args: Any?): Int = db.prepareStatement(sql).use { stmt ->
        args.forEachIndexed { i, arg -> stmt.setObject(i + 1, arg) }
        stmt.executeUpdate()
    }

    private val account = query("SELECT association,scope FROM users WHERE id_user=? AND status=?", user, EUserStatus.Enabled.value) {
        it.getInt(1) to it.getInt(2)
    }.singleOrNull() ?: throw GroupDenied()
    val club = account.first

    private fun events(): List<ClubEvent> {
        val members = query("""
            SELECT c.event,c.member,u.username,c.choice,c.seconds FROM season_choices c
            JOIN users u ON u.id_user=c.member AND u.association=? AND u.status=?
            JOIN event_participations p ON p.event=c.event AND p."user"=c.member AND p.is_joined
            JOIN event_participations me ON me.event=c.event AND me."user"=? AND me.is_joined
            WHERE me.role=? OR c.member=? ORDER BY u.username
        """, club, EUserStatus.Enabled.value, user, EEventRole.Organizer.value, user) {
            Triple(it.getInt(1), it.getInt(2), Attendee(it.getString(3), it.getInt(4), it.getObject(5) as Int?))
        }.groupBy { it.first }
        return query("""
            SELECT e.id_event,e.name,e.start_date_time,e.end_date_time,e.status,e.activity,p.role,s.title,s.revision,s.options
            FROM events e JOIN event_participations p ON p.event=e.id_event AND p.is_joined AND p."user"=?
            LEFT JOIN season_sessions s ON s.event=e.id_event
            WHERE e.association=? AND e.status<>? ORDER BY e.start_date_time DESC,e.id_event
        """, user, club, EEventStatus.Cancelled.value) { r ->
            val start = Instant.fromEpochMilliseconds(r.getTimestamp(3).time)
            val end = r.getTimestamp(4)?.let { Instant.fromEpochMilliseconds(it.time) }
            val phase = EEventStatus.at(EEventStatus[r.getInt(5)], start, end, Clock.System.now())
            val manager = r.getInt(7) == EEventRole.Organizer.value
            val list = members[r.getInt(1)].orEmpty()
            val me = list.find { it.second == user }?.third
            val session = r.getString(8)?.let { title ->
                Training(title, r.getInt(9), Json.decodeFromString(r.getString(10)), me?.choice, me?.seconds,
                    if (manager) list.map { it.third } else emptyList())
            }
            ClubEvent(r.getInt(1), r.getString(2), start.toEpochMilliseconds(), phase.name, r.getString(6), manager, session)
        }
    }

    private fun challenges(): List<Challenge> {
        val contributions = query("""
            SELECT d.challenge,d.member,d.label,d.normalized FROM season_discoveries d
            JOIN season_challenges c ON d.challenge=c.id AND c.association=?
            JOIN users u ON u.id_user=d.member AND u.association=c.association AND u.status=?
            ORDER BY d.challenge,d.normalized,d.member
        """, club, EUserStatus.Enabled.value) { it.getInt(1) to Triple(it.getInt(2), it.getString(3), it.getString(4)) }
            .groupBy({ it.first }, { it.second })
        return query("SELECT id,title,activity,target FROM season_challenges WHERE association=? ORDER BY id DESC", club) {
            val rows = contributions[it.getInt(1)].orEmpty()
            val items = rows.distinctBy { row -> row.third }.map { row -> row.second }
            val mine = rows.filter { row -> row.first == user }.map { row -> row.second }
            Challenge(it.getInt(1), it.getString(2), it.getString(3), it.getInt(4), items.size, items, mine, mine.isNotEmpty())
        }
    }

    fun board(): Board {
        val events = events()
        return Board(account.second >= EUserScope.Admin.value || events.any { it.manager },
            events, challenges(), assets(events).map { it.view })
    }

    fun modify(c: ClubChange) {
        when (c.action) {
            "consent" -> grant(c)
            "challenge" -> {
                if (account.second < EUserScope.Admin.value && events().none { it.manager }) throw GroupDenied()
                require(c.activity in activities && c.title.valid(100) && c.target in 1..500)
                update("INSERT INTO season_challenges(association,title,activity,target) VALUES (?,?,?,?)",
                    club, c.title.trim(), c.activity, c.target)
            }
            "contribute" -> {
                require(c.label.valid(100) && c.label.normalized().isNotBlank())
                if (query("SELECT id FROM season_challenges WHERE id=? AND association=?", c.id, club) { true }.isEmpty())
                    throw GroupDenied()
                update("""INSERT INTO season_discoveries(challenge,member,label,normalized) VALUES(?,?,?,?)
                    ON CONFLICT DO NOTHING""", c.id, user, c.label.trim(), c.label.normalized())
            }
            "plan", "choose", "share" -> training(c)
            else -> throw IllegalArgumentException()
        }
    }

    private fun training(c: ClubChange) {
        // Serialize first publication, choice and result withdrawal on the outing.
        if (query("SELECT id_event FROM events WHERE id_event=? AND association=? FOR UPDATE", c.event, club) { true }.isEmpty())
            throw GroupDenied()
        val outing = events().firstOrNull { it.id == c.event } ?: throw GroupDenied()
        val old = outing.session
        if ((old?.revision ?: 0) != c.revision) throw GroupConflict()
        val before = outing.phase in setOf("Pending", "Scheduled") && outing.start > System.currentTimeMillis()
        when (c.action) {
            "plan" -> {
                if (!outing.manager) throw GroupDenied()
                if (!before || old?.members?.isNotEmpty() == true) throw GroupConflict()
                require(c.title.valid(100) && c.options.size in 2..6 && c.options.all {
                    it.activity != "moto" && it.activity in activities && it.minutes in 1..720 &&
                        it.name.valid(60) && it.gear.valid(160) && it.meeting.valid(160)
                } && c.options.distinctBy { it.name.normalized() }.size == c.options.size)
                update("DELETE FROM season_choices WHERE event=?", c.event)
                update("""INSERT INTO season_sessions(event,revision,title,options) VALUES (?,1,?,?)
                    ON CONFLICT(event) DO UPDATE SET revision=season_sessions.revision+1,title=excluded.title,options=excluded.options""",
                    c.event, c.title.trim(), Json.encodeToString(c.options))
            }
            "choose" -> {
                if (old == null || !before && c.choice != null) throw GroupConflict()
                if (c.choice == null) update("DELETE FROM season_choices WHERE event=? AND member=?", c.event, user)
                else {
                    require(c.choice in old.options.indices)
                    update("""INSERT INTO season_choices(event,member,choice) VALUES (?,?,?)
                        ON CONFLICT(event,member) DO UPDATE SET choice=excluded.choice,seconds=NULL
                        WHERE season_choices.choice<>excluded.choice""", c.event, user, c.choice)
                }
            }
            "share" -> {
                require(c.seconds == null || c.seconds in 1..172800)
                if (update("UPDATE season_choices SET seconds=? WHERE event=? AND member=?", c.seconds, c.event, user) != 1)
                    throw GroupConflict()
            }
        }
    }
}
