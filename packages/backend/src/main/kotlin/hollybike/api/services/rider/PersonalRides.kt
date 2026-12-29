package hollybike.api.services.rider

import hollybike.api.services.validateFixes
import hollybike.api.services.JOURNAL_BYTES
import hollybike.api.services.clearRecordingParts
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import java.sql.Connection

internal class PersonalRideMissing : RuntimeException()
internal class PersonalRideConflict : RuntimeException()

@Serializable
internal data class PersonalRide(
    val name: String, val mode: String, val bike: Int?, val meters: Int, val seconds: Int,
    val ascent: Int, val destination: String?, val breaks: List<Int>, val fixes: List<List<Long>>,
    val activity: String = "moto", val cycle: JsonObject? = null,
) {
    fun validate() {
        require(name.isNotBlank() && name.length <= 512 && (destination?.length ?: 0) <= 1024)
        require(mode in setOf("free", "destination", "loop", "gpx"))
        require((bike ?: 0) >= 0 && meters >= 0 && seconds >= 0 && ascent >= 0)
        validateFixes(fixes, allowAcceleration = true)
        validateActivity(activity, bike, cycle)
        // Resuming and immediately finishing can leave a final empty section.
        var last = 0
        for (index in breaks) {
            require(index in (last + 1)..fixes.size)
            last = index
        }
    }
}

@Serializable internal data class PersonalWrite(val owner: Int, val revision: Int, val ride: PersonalRide)
@Serializable internal data class PersonalDelete(val owner: Int)
@Serializable internal data class PersonalVersion(val id: Long, val revision: Int, val deleted: Boolean)
@Serializable internal data class PersonalIndex(val owner: Int, val rides: List<PersonalVersion>, val more: Boolean)
@Serializable internal data class PersonalReceipt(val owner: Int, val id: Long, val revision: Int, val deleted: Boolean)
@Serializable internal data class PersonalDetail(
    val owner: Int, val id: Long, val revision: Int, val deleted: Boolean, val ride: PersonalRide?,
)

private const val PAGE_SIZE = 100
internal const val PERSONAL_RIDE_BYTES = 1_048_576
// Dart DateTime stores at most 100 million days from the epoch, in microseconds.
private const val LAST_RIDE_ID = 8_640_000_000_000_000_000L

internal fun RiderStore.personalIndex(owner: Int, after: Long): PersonalIndex = account(owner) {
    require(after in 0..LAST_RIDE_ID)
    prepareStatement("""
        SELECT ride_id, revision, journal IS NULL FROM rider_personal_rides
        WHERE owner = ? AND ride_id > ? ORDER BY ride_id LIMIT ?
    """).use {
        it.setInt(1, owner)
        it.setLong(2, after)
        it.setInt(3, PAGE_SIZE + 1)
        it.executeQuery().use { r ->
            val rows = buildList {
                while (r.next()) add(PersonalVersion(r.getLong(1), r.getInt(2), r.getBoolean(3)))
            }
            PersonalIndex(owner, rows.take(PAGE_SIZE), rows.size > PAGE_SIZE)
        }
    }
}

private fun Connection.personalDetail(owner: Int, id: Long): PersonalDetail? {
    require(id in 1..LAST_RIDE_ID)
    return prepareStatement("SELECT revision, journal FROM rider_personal_rides WHERE owner = ? AND ride_id = ?").use {
        it.setInt(1, owner)
        it.setLong(2, id)
        it.executeQuery().use { r ->
            if (!r.next()) return null
            val ride = r.getString(2)?.let { text -> Json.decodeFromString<PersonalRide>(text) }
            PersonalDetail(owner, id, r.getInt(1), ride == null, ride)
        }
    }
}

internal fun RiderStore.personal(owner: Int, id: Long): PersonalDetail = account(owner) {
    personalDetail(owner, id) ?: throw PersonalRideMissing()
}

// All mutations take the same user lock, including the first insert. The login
// supplies the owner for every query; the body only guards against a session switch.
internal fun RiderStore.savePersonal(owner: Int, id: Long, change: PersonalWrite, digest: String? = null): PersonalReceipt {
    if (owner != change.owner) throw RiderDenied()
    require(change.revision >= 0)
    change.ride.validate()
    return account(owner, lock = true) {
        val current = personalDetail(owner, id)
        val revision = current?.revision ?: 0
        if (current != null) {
            // Accept a retry after a lost response. Never replace a different
            // recording that happened to have the same local timestamp.
            if (change.ride == current.ride && change.revision <= revision) {
                return@account PersonalReceipt(owner, id, revision, false)
            }
            if (current.ride?.copy(bike = change.ride.bike, activity = change.ride.activity, cycle = change.ride.cycle) != change.ride) throw PersonalRideConflict()
        }
        if (revision != change.revision) throw PersonalRideConflict()
        val journal = Json.encodeToString(change.ride)
        require(journal.encodeToByteArray().size <= JOURNAL_BYTES)
        prepareStatement("""
            INSERT INTO rider_personal_rides(owner, ride_id, revision, journal, transfer_digest) VALUES (?, ?, 1, ?, ?)
            ON CONFLICT (owner, ride_id) DO UPDATE
                SET revision = rider_personal_rides.revision + 1, journal = EXCLUDED.journal, transfer_digest = EXCLUDED.transfer_digest
        """).use {
            it.setInt(1, owner)
            it.setLong(2, id)
            it.setString(3, journal)
            it.setString(4, digest)
            check(it.executeUpdate() == 1)
        }
        PersonalReceipt(owner, id, revision + 1, false)
    }
}

internal fun RiderStore.deletePersonal(owner: Int, id: Long, change: PersonalDelete): PersonalReceipt {
    if (owner != change.owner) throw RiderDenied()
    require(id in 1..LAST_RIDE_ID)
    return account(owner, lock = true) {
        clearRecordingParts(owner, id)
        // Deleting before the initial upload must also defeat a late first POST.
        prepareStatement("""
            INSERT INTO rider_personal_rides(owner, ride_id, revision) VALUES (?, ?, 1)
            ON CONFLICT (owner, ride_id) DO UPDATE SET journal = NULL, transfer_digest = NULL,
                revision = rider_personal_rides.revision + CASE WHEN rider_personal_rides.journal IS NULL THEN 0 ELSE 1 END
            RETURNING revision
        """).use {
            it.setInt(1, owner)
            it.setLong(2, id)
            it.executeQuery().use { r ->
                check(r.next())
                PersonalReceipt(owner, id, r.getInt(1), true)
            }
        }
    }
}

// A lightweight page for the private web journal. Project only the allowed
// fields in SQL so a page never materialises a hundred complete GPS journals.
@Serializable
internal data class PersonalCard(
    val id: String, val revision: Int, val date: Long, val name: String,
    val meters: Int, val seconds: Int, val ascent: Int, val bike: Int?,
    val activity: String, val cycle: JsonObject?, val destination: String?,
)

@Serializable internal data class PersonalPage(val owner: Int, val rides: List<PersonalCard>, val more: Boolean)
@Serializable internal data class PersonalCorrection(
    val owner: Int, val revision: Int, val activity: String, val bike: Int, val cycle: JsonObject? = null,
)
@Serializable internal data class CorrectionReceipt(val owner: Int, val id: String, val revision: Int, val deleted: Boolean)

internal fun RiderStore.personalCards(owner: Int, after: Long): PersonalPage = account(owner) {
    require(after in 0..LAST_RIDE_ID)
    prepareStatement("""
        WITH page AS MATERIALIZED (
            SELECT ride_id, revision, journal::jsonb AS j FROM rider_personal_rides
            WHERE owner=? AND ride_id>? AND journal IS NOT NULL ORDER BY ride_id LIMIT ?
        )
        SELECT ride_id, revision, j->'fixes'->0->>0, j->>'name', j->>'meters', j->>'seconds',
               j->>'ascent', j->>'bike', COALESCE(j->>'activity','moto'), j->>'cycle', j->>'destination'
        FROM page ORDER BY ride_id
    """).use {
        it.setInt(1, owner)
        it.setLong(2, after)
        it.setInt(3, PAGE_SIZE + 1)
        it.executeQuery().use { r ->
            val rows = buildList {
                while (r.next()) add(PersonalCard(r.getString(1), r.getInt(2), r.getLong(3),
                    r.getString(4), r.getInt(5), r.getInt(6), r.getInt(7), r.getString(8)?.toInt(),
                    r.getString(9), r.getString(10)?.let { data -> Json.decodeFromString<JsonObject>(data) },
                    r.getString(11)))
            }
            PersonalPage(owner, rows.take(PAGE_SIZE), rows.size > PAGE_SIZE)
        }
    }
}

internal fun RiderStore.correctPersonal(owner: Int, id: Long, edit: PersonalCorrection): CorrectionReceipt {
    if (edit.owner != owner) throw RiderDenied()
    validateActivity(edit.activity, edit.bike, edit.cycle)
    return account(owner, lock = true) {
        val current = personalDetail(owner, id) ?: throw PersonalRideMissing()
        val ride = current.ride ?: throw PersonalRideMissing()
        if (edit.revision != current.revision) throw PersonalRideConflict()
        if (edit.bike > 0) prepareStatement("SELECT id FROM rider_bikes WHERE owner=? AND id=?").use {
            it.setInt(1, owner)
            it.setInt(2, edit.bike)
            it.executeQuery().use { r -> if (!r.next()) throw RiderDenied() }
        }
        val journal = Json.encodeToString(ride.copy(bike = edit.bike, activity = edit.activity, cycle = edit.cycle))
        require(journal.encodeToByteArray().size <= JOURNAL_BYTES)
        prepareStatement("UPDATE rider_personal_rides SET revision=revision+1,journal=?,transfer_digest=NULL WHERE owner=? AND ride_id=?").use {
            it.setString(1, journal)
            it.setInt(2, owner)
            it.setLong(3, id)
            check(it.executeUpdate() == 1)
        }
        CorrectionReceipt(owner, id.toString(), current.revision + 1, false)
    }
}
