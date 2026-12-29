package hollybike.api.services

import hollybike.api.types.event.Difficulty
import hollybike.api.types.event.activities
import hollybike.api.types.event.participation.EEventRole
import hollybike.api.types.user.EUserScope
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import java.util.UUID

@Serializable
internal data class SectionEdit(
    val action: String, val id: Int? = null, val name: String = "",
    val activities: List<String> = emptyList(), val leaders: List<Int> = emptyList(),
    val equipment: String = "", val vocabulary: String = "", val value: Boolean? = null,
)

@Serializable
internal data class Section(
    val id: Int, val name: String, val activities: List<String>, val leaders: List<Int>,
    val equipment: String, val vocabulary: String, val subscribed: Boolean,
)

@Serializable
internal data class ClubSections(val canManage: Boolean, val sections: List<Section>)

internal class SectionDenied : RuntimeException()
internal class SectionMissing : RuntimeException()
internal class SectionConflict : RuntimeException()

internal fun Connection.validSection(club: Int, section: Int?, activity: String): Boolean {
    if (activity !in activities) return false
    if (section == null || section == 0) return true
    return prepareStatement("SELECT activities FROM club_sections WHERE association=? AND id=? FOR SHARE").use {
        it.setInt(1, club)
        it.setInt(2, section)
        it.executeQuery().use { r -> r.next() && activity in r.getString(1).split(',') }
    }
}

private fun Connection.sectionList(club: Int, user: Int): List<Section> = prepareStatement("""
    SELECT s.*, COALESCE(me.subscribed, TRUE) AS subscribed,
           ARRAY(SELECT u.id_user FROM club_section_members l JOIN users u ON u.id_user=l.member
                 WHERE l.section=s.id AND l.leader AND u.status=1 AND u.association=s.association
                 ORDER BY u.id_user) AS leaders
    FROM club_sections s LEFT JOIN club_section_members me ON me.section=s.id AND me.member=?
    WHERE s.association=? ORDER BY s.name, s.id
""").use {
    it.setInt(1, user)
    it.setInt(2, club)
    it.executeQuery().use { r ->
        buildList {
            while (r.next()) add(Section(r.getInt("id"), r.getString("name"), r.getString("activities").split(','),
                (r.getArray("leaders").array as Array<*>).map { id -> id as Int },
                r.getString("equipment"), r.getString("vocabulary"), r.getBoolean("subscribed")))
        }
    }
}

internal fun Database.sections(user: Int, change: SectionEdit? = null): ClubSections = transaction(this) {
    val sql = connection.connection as Connection
    val (club, admin) = sql.prepareStatement("""
        SELECT u.association, u.scope FROM users u JOIN associations a ON a.id_association=u.association
        WHERE u.id_user=? AND u.status=1 AND a.status=1
    """ + if (change == null) "" else " FOR UPDATE OF a").use {
        it.setInt(1, user)
        it.executeQuery().use { r ->
            if (!r.next()) throw SectionDenied()
            r.getInt(1) to (r.getInt(2) >= EUserScope.Admin.value)
        }
    }
    val sections = sql.sectionList(club, user)
    if (change == null) return@transaction ClubSections(admin, sections)
    if (!admin && change.action != "subscribe") throw SectionDenied()
    if (change.id != null && sections.none { it.id == change.id }) throw SectionMissing()
    when (change.action) {
        "subscribe" -> sql.prepareStatement("""
            INSERT INTO club_section_members(section,member,subscribed) VALUES(?,?,?)
            ON CONFLICT(section,member) DO UPDATE SET subscribed=EXCLUDED.subscribed
        """).use {
            it.setInt(1, requireNotNull(change.id))
            it.setInt(2, user)
            it.setBoolean(3, requireNotNull(change.value))
            it.executeUpdate()
        }
        "delete" -> sql.prepareStatement("DELETE FROM club_sections WHERE id=? AND association=?").use {
            it.setInt(1, requireNotNull(change.id))
            it.setInt(2, club)
            it.executeUpdate()
        }
        "save" -> {
            val name = change.name.trim()
            require(name.length in 1..60 && name.none(Char::isISOControl))
            require(change.equipment.length <= 300 && change.vocabulary.length <= 100)
            require('\u0000' !in change.equipment && '\u0000' !in change.vocabulary)
            require(change.activities.isNotEmpty() && change.activities.all { it in activities } &&
                change.activities.distinct().size == change.activities.size)
            require(change.leaders.size <= 24 && change.leaders.distinct().size == change.leaders.size)
            if (change.id == null && sections.size >= 64 ||
                sections.any { it.id != change.id && it.name.equals(name, ignoreCase = true) }) throw SectionConflict()
            if (change.id != null) sql.prepareStatement("SELECT DISTINCT activity FROM events WHERE section_id=?").use {
                it.setInt(1, change.id)
                it.executeQuery().use { r -> while (r.next()) if (r.getString(1) !in change.activities) throw SectionConflict() }
            }
            val id = sql.prepareStatement(if (change.id == null)
                "INSERT INTO club_sections(name,activities,equipment,vocabulary,association) VALUES(?,?,?,?,?) RETURNING id"
                else "UPDATE club_sections SET name=?,activities=?,equipment=?,vocabulary=? WHERE association=? AND id=? RETURNING id"
            ).use {
                it.setString(1, name)
                it.setString(2, change.activities.joinToString(","))
                it.setString(3, change.equipment.trim())
                it.setString(4, change.vocabulary.trim())
                it.setInt(5, club)
                if (change.id != null) it.setInt(6, change.id)
                it.executeQuery().use { r -> check(r.next()); r.getInt(1) }
            }
            sql.prepareStatement("UPDATE club_section_members SET leader=FALSE WHERE section=? AND leader").use {
                it.setInt(1, id)
                it.executeUpdate()
            }
            sql.prepareStatement("""
                INSERT INTO club_section_members(section,member,leader)
                SELECT ?,id_user,TRUE FROM users WHERE association=? AND status=1 AND id_user=?
                ON CONFLICT(section,member) DO UPDATE SET leader=TRUE
            """).use {
                it.setInt(1, id)
                it.setInt(2, club)
                for (leader in change.leaders) {
                    it.setInt(3, leader)
                    require(it.executeUpdate() == 1)
                }
            }
        }
        else -> throw IllegalArgumentException()
    }
    ClubSections(admin, sql.sectionList(club, user))
}

@Serializable internal data class DifficultyLink(val token: String, val expires: Long)
@Serializable internal data class PublicStep(val position: Int, val activity: String, val difficulty: Difficulty?)
@Serializable internal data class PublicDifficulty(val activity: String, val steps: List<PublicStep>)

// A separate revocable capability for one published event. Never use a club invitation as a permission.
internal fun Database.difficultyLink(user: Int, event: Int, revoke: Boolean): DifficultyLink? = transaction(this) {
    val sql = connection.connection as Connection
    val expires = sql.prepareStatement("""
        SELECT LEAST(COALESCE(e.end_date_time,e.start_date_time+interval '4 hours'), now()+interval '7 days')
        FROM events e JOIN event_participations p ON p.event=e.id_event
        JOIN users u ON u.id_user=p."user" AND u.association=e.association
        JOIN associations a ON a.id_association=u.association
        WHERE e.id_event=? AND p."user"=? AND p.is_joined AND p.role=? AND u.status=1 AND a.status=1
          AND (? OR (e.status=2 AND COALESCE(e.end_date_time,e.start_date_time+interval '4 hours')>now()))
        FOR UPDATE OF e
    """).use {
        it.setInt(1, event)
        it.setInt(2, user)
        it.setInt(3, EEventRole.Organizer.value)
        it.setBoolean(4, revoke)
        it.executeQuery().use { r -> if (!r.next()) throw SectionDenied() else r.getTimestamp(1).time }
    }
    sql.prepareStatement("DELETE FROM difficulty_links WHERE event=?").use {
        it.setInt(1, event)
        it.executeUpdate()
    }
    if (revoke) return@transaction null
    val token = UUID.randomUUID()
    sql.prepareStatement("INSERT INTO difficulty_links(event,token,expires) VALUES (?,?,?)").use {
        it.setInt(1, event)
        it.setObject(2, token)
        it.setLong(3, expires)
        it.executeUpdate()
    }
    DifficultyLink(token.toString(), expires)
}

internal fun Database.publicDifficulty(token: String): PublicDifficulty = transaction(this) {
    (connection.connection as Connection).prepareStatement("""
        SELECT e.activity, s.position, s.activity, s.difficulty
        FROM difficulty_links d JOIN events e ON d.event=e.id_event
        JOIN associations a ON a.id_association=e.association
        LEFT JOIN event_journey_steps s ON s.event=e.id_event
        WHERE d.token=? AND e.status=2 AND a.status=1 AND d.expires > EXTRACT(EPOCH FROM now())*1000
          AND COALESCE(e.end_date_time,e.start_date_time+interval '4 hours')>now()
        ORDER BY s.position
    """).use {
        it.setObject(1, UUID.fromString(token))
        it.executeQuery().use { r ->
            if (!r.next()) throw SectionMissing()
            PublicDifficulty(r.getString(1), buildList {
                do {
                    if (r.getObject(2) != null) add(PublicStep(r.getInt(2), r.getString(3),
                        r.getString(4)?.let { raw -> Json.decodeFromString<Difficulty>(raw).copy(note = null) }))
                } while (r.next())
            })
        }
    }
}
