package hollybike.api.services.club

import hollybike.api.types.event.EEventStatus
import kotlinx.serialization.Serializable
import java.security.SecureRandom

@Serializable internal data class RallyChange(
    val action: String, val id: Int? = null, val name: String = "", val clue: String = "", val code: String = "",
    val volunteer: Int? = null, val from: Long? = null, val until: Long? = null, val team: String = "",
)
@Serializable internal data class Rally(
    val manager: Boolean, val steps: List<RallyStep>, val team: String?, val members: List<Person>,
    val teams: List<String>, val points: Int, val help: Int,
)
@Serializable internal data class RallyStep(
    val id: Int, val name: String, val clue: String?, val code: String?, val volunteer: Int?,
    val from: Long?, val until: Long?, val done: Boolean, val at: Long?,
    val expected: List<String>, val visits: List<String>,
)
private data class Post(
    val id: Int, val name: String, val clue: String, val code: String, val volunteer: Int?,
    val from: Long?, val until: Long?,
)
private data class Visit(val step: Int, val team: String, val at: Long, val thanks: Boolean)
private const val letters = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
private fun passCode(): String {
    val random = SecureRandom()
    return buildString { repeat(10) { append(letters[random.nextInt(letters.length)]) } }
}

internal fun ClubLife.rally(event: Int, change: RallyChange?): Rally {
    val ride = outing(event)
    val manager = organizer(event)
    val people = participants(event)
    allowed(people.any { it.member == member })
    allowed(ride.phase == EEventStatus.Scheduled || ride.phase == EEventStatus.Now ||
        ride.phase == EEventStatus.Finished || manager && ride.phase == EEventStatus.Pending)
    val posts = db.rows("""
        SELECT id,name,clue,code,volunteer,starts,ends FROM rally_steps WHERE event=? ORDER BY id
    """, event) {
        Post(getInt(1), getString(2), getString(3), getString(4), getObject(5) as Int?,
            getObject(6) as Long?, getObject(7) as Long?)
    }
    val roster = db.rows("""
        SELECT r.member,r.team FROM rally_members r JOIN event_participations p ON p.event=r.event AND p."user"=r.member
        JOIN users u ON u.id_user=r.member WHERE r.event=? AND p.is_joined AND u.status=1 AND u.association=?
    """, event, club) { getInt(1) to getString(2) }.toMap()
    val teams = roster.values.toSortedSet().toList()
    val mine = roster[member]
    val visits = db.rows("""
        SELECT v.step,v.team,v.marked,v.thanks FROM rally_visits v JOIN rally_steps s ON s.id=v.step WHERE s.event=?
    """, event) { Visit(getInt(1), getString(2), getLong(3), getBoolean(4)) }
    val progress = visits.filter { it.team == mine }.associateBy { it.step }
    val next = posts.firstOrNull { it.id !in progress }
    fun staffed(post: Post) = post.volunteer == member && post.from != null && post.until != null &&
        ride.now >= post.from && ride.now < post.until
    fun authorized(post: Post) = manager || staffed(post)
    if (change != null) {
        current(ride.phase != EEventStatus.Finished, "Le rallye est terminé.")
        fun step() = posts.find { it.id == change.id } ?: throw Conflict("Ce poste n’est plus disponible.")
        when (change.action) {
            "add" -> {
                allowed(manager)
                require(posts.size < 100)
                if (change.volunteer != null) {
                    require(people.any { it.member == change.volunteer })
                    val from = requireNotNull(change.from)
                    val until = requireNotNull(change.until)
                    require(from < until && from >= ride.start - 86400000L && until - from in 1..604800000L)
                } else require(change.from == null && change.until == null)
                db.write("""
                    INSERT INTO rally_steps(event,name,clue,code,volunteer,starts,ends) VALUES(?,?,?,?,?,?,?)
                """, event, change.name.clean(80), change.clue.clean(500), passCode(), change.volunteer, change.from, change.until)
            }
            "remove" -> {
                allowed(manager)
                val post = step()
                current(visits.none { it.step == post.id }, "Des équipes ont déjà validé ce passage.")
                db.write("DELETE FROM rally_steps WHERE id=? AND event=?", post.id, event)
            }
            "team" -> {
                current(progress.isEmpty(), "Votre équipe a déjà validé une étape.")
                val name = change.team.clean(40, 2)
                current(visits.none { it.team.equals(name, true) }, "Cette équipe a déjà commencé le rallye.")
                val team = teams.find { it.equals(name, true) } ?: name
                db.write("""
                    INSERT INTO rally_members(event,member,team) VALUES(?,?,?)
                    ON CONFLICT(event,member) DO UPDATE SET team=excluded.team
                """, event, member, team)
            }
            "check" -> {
                val post = step()
                current(mine != null, "Rejoignez une équipe avant de valider le passage.")
                current(change.team.isEmpty() || mine == change.team, "Votre équipe a changé. Vérifiez le passage.")
                current(post.id in progress || post == next, "Validez d’abord l’étape précédente.")
                current(post.code == change.code.trim().uppercase(), "Code incorrect pour cette étape.")
                db.write("INSERT INTO rally_visits(step,team,marked) VALUES(?,?,?) ON CONFLICT DO NOTHING", post.id, mine, ride.now)
            }
            "help" -> {
                val post = step()
                allowed(authorized(post))
                current(db.write("UPDATE rally_visits SET thanks=true WHERE step=? AND team=?", post.id, change.team) == 1,
                    "Cette équipe n’a pas encore validé ce passage.")
            }
            else -> throw IllegalArgumentException()
        }
        return rally(event, null)
    }
    // A volunteer without a team has a post view, with no route clues for other posts.
    val onDuty = !manager && mine == null && posts.any { it.volunteer == member }
    val steps = posts.filter { !onDuty || it.volunteer == member }.map { post ->
        val visit = progress[post.id]
        val dashboard = authorized(post)
        val seen = if (dashboard) visits.filter { it.step == post.id }.map { it.team }.sorted() else emptyList()
        val shift = manager || post.volunteer == member
        RallyStep(post.id, post.name, post.clue.takeIf { dashboard || !onDuty && (post == next || visit != null) },
            post.code.takeIf { dashboard }, post.volunteer.takeIf { shift }, post.from.takeIf { shift }, post.until.takeIf { shift },
            visit != null, visit?.at, if (dashboard) teams - seen.toSet() else emptyList(), seen)
    }
    val thanks = progress.values.count { it.thanks }
    return Rally(manager, steps, mine, if (manager) people else emptyList(), if (onDuty) emptyList() else teams,
        progress.size + thanks, thanks)
}
