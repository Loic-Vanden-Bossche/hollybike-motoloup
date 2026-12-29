package hollybike.api.services.workshop

import hollybike.api.services.group.GroupConflict
import hollybike.api.services.group.GroupDenied
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.event.activities
import java.util.Base64

private const val MONTH = 30L * 24 * 3600000
private val kinds = setOf("barrier", "works", "mud", "carry", "water", "other")

internal fun WorkshopRoom.notes(): List<FieldNote> = sql.prepareStatement("""
    SELECT n.id,n.step,n.kind,n.activity,u.username,n.source,n.posted,n.resolved,n.body,n.lon,n.lat,n.media,n.revision,n.copied_for_review
    FROM workshop_notes n LEFT JOIN users u ON COALESCE(n.checked_by,n.author)=u.id_user AND u.association=?
    WHERE n.event=? ORDER BY n.posted DESC,n.id DESC
""").use {
    it.setInt(1, meta.second)
    it.setInt(2, event)
    it.executeQuery().use { r -> buildList {
        while (r.next()) {
            val step = r.getObject(2) as Int?
            if (step != null && steps.none { it.step == step }) continue
            val point = if (r.getObject(10) == null) null else listOf(r.getDouble(10), r.getDouble(11))
            val review = r.getBoolean(14)
            val who = if (review) "Modèle de voyage" else r.getString(5) ?: "Ancien membre"
            val posted = r.getLong(7)
            add(FieldNote(r.getInt(1), step, r.getString(3), r.getString(4), who,
                r.getString(6), posted, if (review) posted else posted + MONTH, r.getBoolean(8), r.getString(9), point,
                r.getString(12), r.getInt(13)))
        }
    } }
}

internal fun WorkshopRoom.media(id: Int): Pair<String, ByteArray> =
    sql.prepareStatement("SELECT step,media,payload FROM workshop_notes WHERE event=? AND id=? AND media IS NOT NULL").use {
        it.setInt(1, event)
        it.setInt(2, id)
        it.executeQuery().use { r ->
            if (!r.next()) throw GroupDenied()
            (r.getObject(1) as Int?)?.let { id -> step(id) }
            (if (r.getString(2) == "photo") "image/jpeg" else "audio/mp4") to r.getBytes(3)
        }
    }

// The device exports a new JPEG or an audio-only MP4, never an original with a location tag.
private fun WorkshopChange.mediaBytes(): ByteArray? {
    if (media == null) {
        require(payload == null)
        return null
    }
    val raw = Base64.getDecoder().decode(requireNotNull(payload))
    require(raw.size in 16..2 * 1024 * 1024)
    val ascii = raw.toString(Charsets.ISO_8859_1)
    when (media) {
        "photo" -> require(ascii.startsWith("\u00ff\u00d8\u00ff") && ascii.endsWith("\u00ff\u00d9") &&
            "\u00ff\u00e1" !in ascii && "\u00ff\u00ed" !in ascii && "GPSLatitude" !in ascii)
        "audio" -> require(ascii.startsWith("ftyp", 4) && "moov" in ascii && "mdat" in ascii && "soun" in ascii &&
            "vide" !in ascii && "©xyz" !in ascii && "loci" !in ascii && "location.ISO6709" !in ascii)
        else -> throw IllegalArgumentException()
    }
    return raw
}

internal fun WorkshopRoom.note(c: WorkshopChange) {
    if (phase == EEventStatus.Cancelled) throw GroupDenied()
    require(c.kind in kinds)
    if (c.action == "update") {
        val note = notes().firstOrNull { it.id == c.id } ?: throw GroupDenied()
        if (note.revision != c.revision) throw GroupConflict()
        sql.prepareStatement("""
            UPDATE workshop_notes SET posted=?,revision=revision+1,kind=?,body=?,resolved=?,checked_by=?,source='club',copied_for_review=FALSE
            WHERE event=? AND id=? AND revision=?
        """).use {
            it.setLong(1, now)
            it.setString(2, c.kind)
            it.setString(3, c.body(optional = note.media != null))
            it.setBoolean(4, requireNotNull(c.resolved))
            it.setInt(5, self)
            it.setInt(6, event)
            it.setInt(7, note.id)
            it.setInt(8, note.revision)
            if (it.executeUpdate() != 1) throw GroupConflict()
        }
        return
    }
    // A rider may report an obstacle affecting a different practice on this portion.
    c.step?.let { step(it) }
    require(c.activity in activities)
    val point = c.point
    require(point == null || point.size == 2 && point[0] in -180.0..180.0 && point[1] in -90.0..90.0)
    val at = c.observed ?: now
    require(at in 1..now + 300000)
    if (c.clientId != null) {
        require(c.clientId.matches(Regex("[a-zA-Z0-9-]{1,96}")))
        sql.prepareStatement("SELECT id FROM workshop_notes WHERE event=? AND author=? AND client_id=?").use {
            it.setInt(1, event)
            it.setInt(2, self)
            it.setString(3, c.clientId)
            it.executeQuery().use { r -> if (r.next()) return }
        }
    }
    val bytes = c.mediaBytes()
    if (bytes != null) {
        sql.prepareStatement("SELECT count(*) FROM workshop_notes WHERE event=? AND media IS NOT NULL").use {
            it.setInt(1, event)
            it.executeQuery().use { r -> if (r.next() && r.getInt(1) >= 100) throw GroupConflict() }
        }
    }
    sql.prepareStatement("""
        INSERT INTO workshop_notes(event,step,author,client_id,kind,activity,source,posted,body,lon,lat,media,payload)
        VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)
    """).use {
        it.setInt(1, event)
        it.setObject(2, c.step)
        it.setInt(3, self)
        it.setString(4, c.clientId)
        it.setString(5, c.kind)
        it.setString(6, c.activity)
        it.setString(7, if (c.observed == null) "club" else "terrain")
        it.setLong(8, at)
        it.setString(9, c.body(optional = bytes != null))
        it.setObject(10, point?.get(0))
        it.setObject(11, point?.get(1))
        it.setString(12, c.media)
        it.setBytes(13, bytes)
        it.executeUpdate()
    }
}
