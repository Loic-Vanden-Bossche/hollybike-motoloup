package hollybike.api.services.club

import hollybike.api.services.notifications.insertNotice
import hollybike.api.types.websocket.ClubNotification
import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.ZoneId

@Serializable
internal data class SeasonChange(
    val action: String, val member: Int? = null, val until: Long? = null, val sections: List<Int> = emptyList(),
    val members: List<Int> = emptyList(), val message: String = "", val enabled: Boolean? = null,
)
@Serializable internal data class SeasonSection(val id: Int, val name: String)
@Serializable internal data class Membership(
    val member: Int, val name: String, val until: Long?, val sections: List<Int>, val renew: Boolean, val enabled: Boolean,
)
@Serializable internal data class Season(
    val year: Int, val admin: Boolean, val sections: List<SeasonSection>, val members: List<Membership>, val me: Int,
)

internal fun ClubLife.season(year: Int, change: SeasonChange?): Season {
    require(year in 2000..2100)
    if (change != null) {
        if (change.action != "preference") allowed(admin)
        // Serialize the recipient check with renewals, section edits and opt-outs.
        db.exists("SELECT 1 FROM associations WHERE id_association=? FOR UPDATE", club)
    }
    val sections = db.rows("SELECT id,name FROM club_sections WHERE association=? ORDER BY name,id", club) {
        SeasonSection(getInt(1), getString(2))
    }
    val soon = System.currentTimeMillis() + 30L * 86400000
    fun members() = db.rows("""
        SELECT u.id_user,u.username,m.expires,o.member IS NULL,
            ARRAY(SELECT s.section FROM season_sections s JOIN club_sections c ON c.id=s.section
                  WHERE s.member=u.id_user AND s.association=u.association AND c.association=u.association
                    AND s.season=? ORDER BY s.section)
        FROM users u LEFT JOIN member_seasons m ON m.association=u.association AND m.member=u.id_user AND m.season=?
        LEFT JOIN season_opt_out o ON o.member=u.id_user
        WHERE u.association=? AND u.status=1 AND (? OR u.id_user=?) ORDER BY u.username,u.id_user
    """, year, year, club, admin, member) {
        val until = getObject(3) as Long?
        Membership(getInt(1), getString(2), until, (getArray(5).array as Array<*>).map { it as Int },
            until == null || until <= soon, getBoolean(4))
    }
    when (change?.action) {
        null -> Unit
        "preference" -> if (requireNotNull(change.enabled)) {
            db.write("DELETE FROM season_opt_out WHERE member=?", member)
        } else db.write("INSERT INTO season_opt_out(member) VALUES(?) ON CONFLICT DO NOTHING", member)
        "save" -> {
            val user = requireNotNull(change.member)
            val until = requireNotNull(change.until)
            require(until in 946684800000L..4165516799999L)
            require(change.sections.distinct() == change.sections && change.sections.all { id -> sections.any { it.id == id } })
            allowed(db.exists("SELECT 1 FROM users WHERE association=? AND id_user=? AND status=1 FOR SHARE", club, user))
            db.write("""
                INSERT INTO member_seasons(association,member,season,expires) VALUES (?,?,?,?)
                ON CONFLICT (association,member,season) DO UPDATE SET expires=excluded.expires
            """, club, user, year, until)
            db.write("DELETE FROM season_sections WHERE association=? AND member=? AND season=?", club, user, year)
            for (section in change.sections) db.write("INSERT INTO season_sections VALUES(?,?,?,?)", club, user, year, section)
        }
        "remind" -> {
            val message = change.message.clean(500)
            val selected = change.members.toSet()
            require(selected.isNotEmpty())
            val recipients = members().filter { it.member in selected && it.renew && it.enabled }
            current(recipients.size == selected.size, "La liste des destinataires a changé. Préparez à nouveau les relances.")
            val date = Instant.now().atZone(ZoneId.of("Europe/Paris")).toLocalDate()
            for (person in recipients) {
                db.insertNotice(person.member, ClubNotification("Adhésion · Saison $year", message), "season/$club/$year/$date")
            }
        }
        else -> throw IllegalArgumentException()
    }
    return Season(year, admin, sections, members(), member)
}
