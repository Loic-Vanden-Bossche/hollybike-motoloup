package hollybike.api.services.workshop

import hollybike.api.services.group.GroupConflict
import hollybike.api.services.group.GroupDenied
import hollybike.api.services.group.invalidateRidePlans
import hollybike.api.services.notifications.insertNotice
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.journey.minMaxAltitude
import hollybike.api.types.journey.totalHeightDifference
import hollybike.api.types.websocket.BoardNotification
import kotlinx.serialization.json.Json

internal fun WorkshopRoom.previous(step: StepRef, version: Int): Pair<Variant, ByteArray> =
    sql.prepareStatement("SELECT summary,geojson FROM workshop_routes WHERE step=? AND version=?").use {
        it.setInt(1, step.step)
        it.setInt(2, version)
        it.executeQuery().use { r ->
            if (!r.next()) throw GroupConflict()
            Json.decodeFromString<Variant>(r.getString(1)) to r.getBytes(2)
        }
    }

internal fun WorkshopRoom.propose(step: StepRef, body: String, summary: Variant, bytes: ByteArray, archive: Boolean = false) {
    if (!archive) {
        sql.prepareStatement("SELECT count(*) FROM workshop_routes WHERE step=? AND state IN ('pending','approved')").use {
            it.setInt(1, step.step)
            it.executeQuery().use { r ->
                if (r.next() && r.getInt(1) >= 24) throw GroupConflict()
            }
        }
    }
    sql.prepareStatement("""
        INSERT INTO workshop_routes(step,author,posted,body,base,state,version,summary,geojson)
        VALUES(?,?,?,?,?,?,?,?,?)
    """).use {
        it.setInt(1, step.step)
        it.setInt(2, self)
        it.setLong(3, now)
        it.setString(4, body)
        it.setString(5, step.base)
        it.setString(6, if (archive) "history" else "pending")
        it.setObject(7, step.version.takeIf { archive })
        it.setString(8, Json.encodeToString(summary))
        it.setBytes(9, bytes)
        it.executeUpdate()
    }
}

internal fun WorkshopRoom.review(c: WorkshopChange) {
    beforeDeparture()
    val ref = step(c.step)
    when (c.action) {
        "assign" -> {
            organizer()
            val member = c.member
            if (member != null && affected(ref).none { it.id == member }) throw GroupDenied()
            sql.prepareStatement("UPDATE event_journey_steps SET reviewer=? WHERE id_event_journey_step=?").use {
                it.setObject(1, member)
                it.setInt(2, ref.step)
                it.executeUpdate()
            }
        }
        "comment" -> {
            val km = c.km
            if (km != null) require(km.isFinite() && km in 0.0..((ref.route.meters ?: 5_000_000) / 1000.0 + .05))
            sql.prepareStatement("INSERT INTO workshop_comments(step,author,posted,km,body) VALUES(?,?,?,?,?)").use {
                it.setInt(1, ref.step)
                it.setInt(2, self)
                it.setLong(3, now)
                it.setObject(4, km)
                it.setString(5, c.body())
                it.executeUpdate()
            }
        }
        "restore" -> {
            current(c)
            val (summary, track) = previous(ref, requireNotNull(c.version))
            val source = WorkshopTrack.read(track)
            require(source.activity == null || source.activity == ref.activity)
            propose(ref, c.body(), summary, track)
        }
        "approve", "decline" -> {
            organizer()
            current(c)
            val approve = c.action == "approve"
            if (approve) {
                sql.prepareStatement("UPDATE workshop_routes SET state='pending' WHERE state='approved' AND step=?").use {
                    it.setInt(1, ref.step)
                    it.executeUpdate()
                }
            }
            sql.prepareStatement("""
                UPDATE workshop_routes SET state=? WHERE step=? AND id=? AND state IN ('pending','approved')
                  AND (base=? OR NOT ?)
            """).use {
                it.setString(1, if (approve) "approved" else "declined")
                it.setInt(2, ref.step)
                it.setInt(3, requireNotNull(c.id))
                it.setString(4, ref.base)
                it.setBoolean(5, approve)
                if (it.executeUpdate() != 1) throw GroupConflict()
            }
        }
    }
}

internal data class Publication(val step: StepRef, val id: Int, val summary: Variant, val data: ByteArray) {
    val path get() = "j/$id/f"
}

internal fun WorkshopRoom.preparePublication(c: WorkshopChange): Publication {
    organizer()
    beforeDeparture()
    val ref = current(c)
    return sql.prepareStatement("""
        SELECT nextval(pg_get_serial_sequence('journeys','id_journey')),summary,geojson
        FROM workshop_routes WHERE step=? AND id=? AND base=? AND state='approved'
    """).use {
        it.setInt(1, ref.step)
        it.setInt(2, requireNotNull(c.id))
        it.setString(3, ref.base)
        it.executeQuery().use { r ->
            if (!r.next()) throw GroupConflict()
            Publication(ref, r.getInt(1), Json.decodeFromString<Variant>(r.getString(2)), r.getBytes(3))
        }
    }
}

internal fun WorkshopRoom.publish(
    c: WorkshopChange, publication: Publication, previous: WorkshopTrack, original: ByteArray, track: WorkshopTrack,
) {
    organizer()
    beforeDeparture()
    // Recheck the revision and the decision after object storage I/O.
    val ref = current(c)
    sql.prepareStatement("""
        UPDATE workshop_routes SET state='published'
        WHERE id=? AND step=? AND base=? AND state='approved'
          AND NOT EXISTS(SELECT 1 FROM users_journeys WHERE event_journey_step=?)
    """).use {
        it.setInt(1, requireNotNull(c.id))
        it.setInt(2, ref.step)
        it.setString(3, ref.base)
        it.setInt(4, ref.step)
        if (it.executeUpdate() != 1) throw GroupConflict()
    }
    propose(ref, "", previous.summary(ref.route.id, ref.route.name, ref.activity, ref.pauses), original, archive = true)
    val title = "${ref.name.take(960)} · Version ${ref.version + 1}"
    val elevation = track.source.minMaxAltitude
    val change = track.source.totalHeightDifference
    sql.prepareStatement("""
        INSERT INTO journeys(id_journey,name,file,creator,association,total_distance,min_elevation,max_elevation,
                             total_elevation_gain,total_elevation_loss)
        VALUES(?,?,?,?,?,?,?,?,?,?)
    """).use {
        it.setInt(1, publication.id)
        it.setString(2, title)
        it.setString(3, publication.path)
        it.setInt(4, self)
        it.setInt(5, meta.second)
        it.setInt(6, track.meters)
        it.setObject(7, elevation?.first)
        it.setObject(8, elevation?.second)
        it.setDouble(9, change.first)
        it.setDouble(10, change.second)
        it.executeUpdate()
    }
    sql.invalidateRidePlans(step = ref.step)
    sql.prepareStatement("""
        UPDATE event_journey_steps SET journey=?,workshop_version=workshop_version+1,reviewer=NULL,
            pause_minutes=?,difficulty=NULL,update_date_time=NOW() AT TIME ZONE 'UTC'
        WHERE id_event_journey_step=? AND workshop_version=?
    """).use {
        it.setInt(1, publication.id)
        it.setString(2, publication.summary.pauses.takeIf { values -> values.isNotEmpty() }?.joinToString(","))
        it.setInt(3, ref.step)
        it.setInt(4, ref.version)
        if (it.executeUpdate() != 1) throw GroupConflict()
    }
    sql.prepareStatement("UPDATE events SET update_date_time=NOW() AT TIME ZONE 'UTC' WHERE id_event=?").use {
        it.setInt(1, event)
        it.executeUpdate()
    }
    if (phase == EEventStatus.Scheduled) {
        val message = BoardNotification(event, "${meta.first} · $title", "workshop")
        ride.recipients { ride.allowedStep(it, ref.step, ref.activity) }.forEach { sql.insertNotice(it, message) }
    }
}
