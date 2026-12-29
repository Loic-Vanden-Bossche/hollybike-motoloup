package hollybike.api.services.seasonclub

import hollybike.api.services.group.GroupConflict
import hollybike.api.services.group.GroupDenied
import hollybike.api.services.storage.StorageService
import hollybike.api.services.workshop.WorkshopTrack
import hollybike.api.types.user.EUserStatus
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.security.MessageDigest
import java.sql.Connection
import java.time.Instant
import java.time.ZoneOffset
import java.util.Base64
import kotlin.math.*

@Serializable
internal data class Asset(
    val key: String, val event: Int, val kind: String, val label: String, val mine: Boolean, val allowed: Boolean,
    val url: String? = null, val lines: List<List<List<Double>>> = emptyList(),
)
internal data class Source(val view: Asset, val path: String?, val permission: Long)

internal fun SeasonRoom.assets(events: List<ClubEvent>): List<Source> {
    val finished = events.filter { it.phase == "Finished" }.map { it.id }.toSet()
    if (finished.isEmpty()) return emptyList()
    // Paths are looked up on every read. A grant never confers access to another person's files.
    return query("""
        WITH enrolled AS (
            SELECT p.event,p."user" AS member,p.journey,p.id_participation,u.username
            FROM event_participations p JOIN users u ON u.id_user=p."user" AND u.status=?
            JOIN events e ON p.event=e.id_event AND e.association=u.association
            JOIN event_participations me ON me.event=p.event AND me.is_joined AND me."user"=?
            WHERE u.association=? AND p.is_joined
        ), items AS (
            SELECT event,member,'credit:'||event||':'||member AS item,username AS caption,NULL AS path FROM enrolled
            UNION ALL
            SELECT p.event,p.member,'photo:'||i.id_event_image,'Photo '||i.id_event_image,i.path
            FROM enrolled p JOIN event_images i ON i.event=p.event AND i.owner=p.member
            UNION ALL
            SELECT p.event,p.member,'track:'||j.id_user_journey,'Tracé '||j.id_user_journey,j.journey
            FROM enrolled p JOIN users_journeys j ON j.event=p.event AND j."user"=p.member
            WHERE j.journey IS NOT NULL AND (p.journey=j.id_user_journey OR EXISTS (
                SELECT 1 FROM event_participation_step_journeys s JOIN event_journey_steps t
                ON t.id_event_journey_step=s.event_journey_step WHERE s.event_participation=p.id_participation
                AND s.journey=j.id_user_journey AND t.event=p.event AND t.id_event_journey_step=j.event_journey_step))
        )
        SELECT i.event,i.member,i.item,i.caption,i.path,g.id FROM items i
        LEFT JOIN season_permissions g ON g.member=i.member AND g.event=i.event AND g.item=i.item
        WHERE i.member=? OR g.id IS NOT NULL ORDER BY i.event,i.item
    """, EUserStatus.Enabled.value, user, club, user) { r ->
        val key = r.getString(3)
        val permission = r.getLong(6)
        val file = r.getString(5)
        val kind = key.substringBefore(':')
        Source(Asset(key, r.getInt(1), kind, r.getString(4), r.getInt(2) == user, permission != 0L,
            if (kind == "photo" && r.getInt(1) in finished) sign(file) else null), file, permission)
    }.filter { it.view.event in finished }
}

internal fun SeasonRoom.grant(change: ClubChange) {
    require(change.key.valid(64) && change.allowed != null)
    if (!change.allowed) {
        update("DELETE FROM season_permissions WHERE member=? AND item=?", user, change.key)
        return
    }
    val asset = board().assets.firstOrNull { it.key == change.key && it.mine } ?: throw GroupDenied()
    update("INSERT INTO season_permissions(event,member,item) VALUES(?,?,?) ON CONFLICT DO NOTHING",
        asset.event, user, asset.key)
}

@Serializable
internal data class Edition(
    val action: String, val title: String, val events: List<Int>, val keys: List<String>,
    val challenges: List<Int> = emptyList(), val revision: String? = null,
)
@Serializable
internal data class Proof(val revision: String, val assets: List<Asset>, val missing: List<String>)
@Serializable
internal data class Printable(val html: String)

internal class SeasonClubStore(private val db: Database, private val sign: (String) -> String) {
    private fun <T> read(user: Int, change: ClubChange? = null, body: SeasonRoom.() -> T): T = transaction(db) {
        val sql = connection.connection as Connection
        if (change == null) sql.createStatement().use { it.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY") }
        val room = SeasonRoom(sql, user, sign)
        if (change != null) room.modify(change)
        room.body()
    }

    fun view(user: Int, change: ClubChange? = null) = read(user, change) { board() }

    internal data class Cut(val events: List<ClubEvent>, val sources: List<Source>, val goals: List<Challenge>)

    private fun select(user: Int, edition: Edition) = read(user) {
        require(edition.title.valid(100) && edition.events.size in 1..12 && edition.keys.size <= 32 &&
            edition.challenges.size <= 12 && edition.events.distinct() == edition.events &&
            edition.keys.distinct() == edition.keys && edition.challenges.distinct() == edition.challenges)
        val b = board()
        val chosen = edition.events.map { id ->
            b.events.find { it.id == id && it.phase == "Finished" }?.copy(session = null) ?: throw GroupConflict()
        }
        val byKey = assets(chosen).filter { it.view.allowed }.associateBy { it.view.key }
        Cut(chosen, edition.keys.mapNotNull { byKey[it] }.map { it.copy(view = it.view.copy(url = null)) },
            edition.challenges.map { id ->
                b.challenges.find { it.id == id }?.copy(items = emptyList(), mine = emptyList(), badge = false) ?: throw GroupConflict()
            })
    }

    // Do not hold database locks during storage I/O. A second snapshot detects changes
    // including revocation followed by a new grant of the same item.
    suspend fun book(user: Int, e: Edition, load: suspend (String) -> ByteArray?): Pair<Proof, Printable?> {
        val cut = select(user, e)
        val digest = MessageDigest.getInstance("SHA-256")
        digest.update(Json.encodeToString(e.copy(action = "preview", revision = null)).encodeToByteArray())
        digest.update(Json.encodeToString(cut.events).encodeToByteArray())
        digest.update(Json.encodeToString(cut.goals).encodeToByteArray())
        val photos = mutableMapOf<String, String>()
        var size = 0L
        val assets = cut.sources.mapNotNull { source ->
            val a = source.view
            digest.update("${a.key}/${source.permission}/${a.label}".encodeToByteArray())
            if (source.path == null) return@mapNotNull a
            val bytes = load(source.path) ?: return@mapNotNull null
            size += bytes.size
            if (size > 24L * 1024 * 1024) throw IllegalArgumentException()
            digest.update(bytes)
            if (a.kind == "track") {
                val track = try {
                    WorkshopTrack.read(bytes)
                } catch (x: CancellationException) {
                    throw x
                } catch (_: RuntimeException) {
                    return@mapNotNull null
                }
                a.copy(lines = track.preview())
            } else {
                val type = when {
                    bytes.size < 12 -> return@mapNotNull null
                    bytes[0] == (-1).toByte() && bytes[1] == (-40).toByte() -> "jpeg"
                    bytes[0] == 0x89.toByte() && bytes[1] == 0x50.toByte() -> "png"
                    bytes.decodeToString(8, 12) == "WEBP" -> "webp"
                    else -> return@mapNotNull null
                }
                if (e.action == "export") photos[a.key] = "data:image/$type;base64," + Base64.getEncoder().encodeToString(bytes)
                a.copy(url = sign(source.path))
            }
        }
        val proof = Proof(digest.digest().toHexString(), assets, e.keys.filter { key -> assets.none { it.key == key } })
        if (e.action != "export") return proof to null
        if (proof.missing.isNotEmpty() || e.revision != proof.revision) throw GroupConflict()
        val book = render(e.title, cut, assets, photos)
        if (cut != select(user, e)) throw GroupConflict()
        return proof to Printable(book)
    }
}

private fun String.html() = replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")

private fun drawing(lines: List<List<List<Double>>>): String {
    val pts = lines.flatten()
    val west = pts.minOf { it[0] }
    val north = pts.maxOf { it[1] }
    val ratio = cos(Math.toRadians(north)).coerceAtLeast(.02)
    val width = (pts.maxOf { it[0] } - west) * ratio
    val height = north - pts.minOf { it[1] }
    val zoom = min(680.0 / max(.00001, width), 320.0 / max(.00001, height))
    return buildString {
        append("""<svg role="img" aria-label="Tracé du parcours" viewBox="0 0 720 360">""")
        for (line in lines) {
            val xy = line.joinToString(" ") { p ->
                val x = 360 + ((p[0] - west) * ratio - width/2) * zoom
                val y = 180 + (north - p[1] - height/2) * zoom
                "${x.roundToInt()},${y.roundToInt()}"
            }
            append("""<polyline stroke="#047969" stroke-width="4" fill="none" points="$xy"/>""")
        }
        append("</svg>")
    }
}

private fun render(title: String, cut: SeasonClubStore.Cut, assets: List<Asset>, photos: Map<String, String>) = buildString {
    append("""<!doctype html><html lang="fr"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'">
        <title>${title.html()}</title><style>
        body{max-width:760px;margin:auto;padding:5vw;font:17px/1.5 system-ui;color:#14292f}
        header{padding:32px;background:#10292e;color:white;border-radius:26px;border-top:8px solid #ff9559}
        h1{font-size:clamp(28px,6vw,58px);line-height:1.04}small{color:#56e3ca;font-weight:bold}
        section{margin:42px 0;break-before:page}figure{break-inside:avoid;margin:20px 0}
        img,svg{width:100%;border-radius:18px;background:#edfaf6}h2{border-left:6px solid #ff9559;padding-left:14px}
        @media print{header{background:white;color:black}img{max-height:70vh;object-fit:contain}}
        </style><header><small>HOLLYBIKE · RÉCIT DE SAISON</small><h1>${title.html()}</h1>
        Édition réservée aux inscrits communs aux sorties sélectionnées.</header>""")
    cut.goals.forEach { append("<p>${it.title.html()} · ${it.progress} sur ${it.target}</p>") }
    for (event in cut.events) {
        val date = Instant.ofEpochMilli(event.start).atZone(ZoneOffset.UTC).toLocalDate()
        append("<section><h2>${event.name.html()}</h2><p>${date.dayOfMonth}/${date.monthValue}/${date.year} · ${event.activity.html()}</p>")
        for (asset in assets.filter { it.event == event.id }) {
            when (asset.kind) {
                "photo" -> append("""<figure><img alt="Photo de la sortie" src="${photos.getValue(asset.key)}"></figure>""")
                "track" -> append("<figure>${drawing(asset.lines)}</figure>")
                "credit" -> append("<p>Avec ${asset.label.html()}</p>")
            }
        }
        append("</section>")
    }
    append("</html>")
}
