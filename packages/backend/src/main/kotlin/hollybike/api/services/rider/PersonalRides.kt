package hollybike.api.services.rider

import hollybike.api.services.validateFixes
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.sql.Connection

internal class PersonalRideMissing : RuntimeException()
internal class PersonalRideConflict : RuntimeException()

@Serializable
internal data class PersonalRide(
    val name: String, val mode: String, val bike: Int?, val meters: Int, val seconds: Int,
    val ascent: Int, val destination: String?, val breaks: List<Int>, val fixes: List<List<Long>>,
) {
    fun validate() {
        require(name.isNotBlank() && name.length <= 512 && (destination?.length ?: 0) <= 1024)
        require(mode in setOf("free", "destination", "loop"))
        require((bike ?: 0) >= 0 && meters >= 0 && seconds >= 0 && ascent >= 0)
        validateFixes(fixes, allowAcceleration = true)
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
internal fun RiderStore.savePersonal(owner: Int, id: Long, change: PersonalWrite): PersonalReceipt {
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
            if (current.ride?.copy(bike = change.ride.bike) != change.ride) throw PersonalRideConflict()
        }
        if (revision != change.revision) throw PersonalRideConflict()
        val journal = Json.encodeToString(change.ride)
        require(journal.encodeToByteArray().size <= PERSONAL_RIDE_BYTES)
        prepareStatement("""
            INSERT INTO rider_personal_rides(owner, ride_id, revision, journal) VALUES (?, ?, 1, ?)
            ON CONFLICT (owner, ride_id) DO UPDATE
                SET revision = rider_personal_rides.revision + 1, journal = EXCLUDED.journal
        """).use {
            it.setInt(1, owner)
            it.setLong(2, id)
            it.setString(3, journal)
            check(it.executeUpdate() == 1)
        }
        PersonalReceipt(owner, id, revision + 1, false)
    }
}

internal fun RiderStore.deletePersonal(owner: Int, id: Long, change: PersonalDelete): PersonalReceipt {
    if (owner != change.owner) throw RiderDenied()
    require(id in 1..LAST_RIDE_ID)
    return account(owner, lock = true) {
        // Deleting before the initial upload must also defeat a late first POST.
        prepareStatement("""
            INSERT INTO rider_personal_rides(owner, ride_id, revision) VALUES (?, ?, 1)
            ON CONFLICT (owner, ride_id) DO UPDATE SET journal = NULL,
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
