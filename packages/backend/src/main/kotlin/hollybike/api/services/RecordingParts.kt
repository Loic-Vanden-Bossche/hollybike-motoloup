package hollybike.api.services

import hollybike.api.repository.User
import hollybike.api.services.rider.*
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.jetbrains.exposed.v1.jdbc.Database
import java.security.MessageDigest
import java.sql.Connection
import java.util.Base64
import java.util.HexFormat

internal const val PART_BYTES = 384 * 1024
internal const val JOURNAL_BYTES = PART_BYTES * 16
internal const val JOURNAL_POINTS = 86400

// Digest identifies the exact, immutable JSON body, including owner, target and metadata.
// A zero personal id refers to a club journal. No session token is ever stored here.
@Serializable
internal data class RecordingPart(
    val owner: Int, val digest: String, val size: Int, val action: String,
    val personal: Long = 0, val index: Int? = null, val payload: String? = null,
) {
    val count get() = (size + PART_BYTES - 1) / PART_BYTES

    fun validate() {
        require(personal >= 0 && digest.matches(Regex("[a-f0-9]{64}")) && size in 1..JOURNAL_BYTES)
        when (action) {
            "part" -> require(index != null && index in 0 until count && payload != null)
            "status", "finish", "discard" -> require(index == null && payload == null)
            else -> throw IllegalArgumentException()
        }
    }
}

@Serializable
internal data class PartProgress(
    val owner: Int, val digest: String, val received: List<Int>, val deleted: Boolean,
    val journey: Int? = null, val id: Long? = null, val revision: Int? = null,
)

internal fun Connection.clearRecordingParts(owner: Int, personal: Long, digest: String? = null) {
    val clause = if (digest == null) "" else " AND digest=?"
    prepareStatement("DELETE FROM recording_parts WHERE owner=? AND personal=?$clause").use {
        it.setInt(1, owner)
        it.setLong(2, personal)
        if (digest != null) it.setString(3, digest)
        it.executeUpdate()
    }
}

internal fun Connection.expireRecordingParts() {
    prepareStatement("DELETE FROM recording_parts WHERE touched < NOW() - INTERVAL '7 days'").use { it.executeUpdate() }
}

internal class RecordingParts(db: Database, private val club: UserEventPositionService) {
    private val store = RiderStore(db)

    private fun Connection.receipt(part: RecordingPart): PartProgress? {
        val privateRide = part.personal != 0L
        val query = if (privateRide) """
            SELECT revision, journal IS NULL, transfer_digest FROM rider_personal_rides
            WHERE owner=? AND ride_id=?
        """ else """SELECT id_user_journey FROM users_journeys WHERE "user"=? AND offline_digest=?"""
        return prepareStatement(query).use {
            it.setInt(1, part.owner)
            if (privateRide) it.setLong(2, part.personal) else it.setString(2, part.digest)
            it.executeQuery().use { r ->
                if (!r.next()) return null
                val result = PartProgress(part.owner, part.digest, (0 until part.count).toList(), deleted = false)
                if (!privateRide) return result.copy(journey = r.getInt(1))
                if (r.getBoolean(2)) throw PersonalRideConflict()
                if (r.getString(3) != part.digest) return null
                result.copy(id = part.personal, revision = r.getInt(1))
            }
        }
    }

    private fun Connection.accept(part: RecordingPart) {
        val index = requireNotNull(part.index)
        val data = Base64.getDecoder().decode(requireNotNull(part.payload))
        require(data.size == minOf(PART_BYTES, part.size - index * PART_BYTES))
        // At most eight full-size transfers in progress per account. Retries at
        // the limit still succeed and can release their space by finishing.
        prepareStatement("""
            INSERT INTO recording_parts(owner,personal,digest,part,payload) VALUES(?,?,?,?,?)
            ON CONFLICT(owner,personal,digest,part) DO UPDATE SET touched=NOW()
            WHERE recording_parts.payload=EXCLUDED.payload
        """).use {
            it.setInt(1, part.owner)
            it.setLong(2, part.personal)
            it.setString(3, part.digest)
            it.setInt(4, index)
            it.setBytes(5, data)
            if (it.executeUpdate() != 1) throw RecordingConflict()
        }
        val used = prepareStatement("SELECT count(*) FROM recording_parts WHERE owner=?").use {
            it.setInt(1, part.owner)
            it.executeQuery().use { r -> r.next(); r.getInt(1) }
        }
        if (used > 128) throw RecordingConflict()
    }

    suspend fun process(user: User, part: RecordingPart): PartProgress {
        if (user.id.value != part.owner) throw RecordingDenied()
        part.validate()
        val assembling = part.action == "finish"
        val bytes = if (assembling) ByteArray(part.size) else null
        val status = store.account(part.owner, lock = true) {
            if (part.action == "discard") {
                clearRecordingParts(part.owner, part.personal, part.digest)
                return@account PartProgress(part.owner, part.digest, emptyList(), deleted = false)
            }
            receipt(part)?.let { return@account it }
            if (part.action == "part") accept(part)
            val columns = if (assembling) "part,payload" else "part"
            val received = prepareStatement("""
                SELECT $columns FROM recording_parts WHERE owner=? AND personal=? AND digest=? ORDER BY part
            """).use {
                it.setInt(1, part.owner)
                it.setLong(2, part.personal)
                it.setString(3, part.digest)
                it.executeQuery().use { r -> buildList {
                    while (r.next()) {
                        val index = r.getInt(1)
                        if (index >= part.count) throw RecordingConflict()
                        add(index)
                        if (bytes != null) {
                            val data = r.getBytes(2)
                            if (data.size != minOf(PART_BYTES, part.size - index * PART_BYTES)) throw RecordingConflict()
                            data.copyInto(bytes, index * PART_BYTES)
                        }
                    }
                } }
            }
            PartProgress(part.owner, part.digest, received, deleted = false)
        }
        if (bytes == null || status.journey != null || status.revision != null) return status
        if (status.received.size != part.count) throw RecordingConflict()
        val actual = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(bytes))
        require(actual == part.digest)
        // Do not hold an SQL connection during trajectory smoothing or file I/O.
        // Each existing importer rechecks its own target and commits its receipt
        // atomically, so a lost final response is recovered via status.
        val text = bytes.decodeToString(throwOnInvalidSequence = true)
        val result = if (part.personal == 0L) {
            val journey = try {
                club.importRecording(user, Json.decodeFromString<OfflineRecording>(text), actual)
            } catch (e: AlreadyImported) {
                e.journey
            }
            status.copy(journey = journey)
        } else {
            val saved = store.savePersonal(part.owner, part.personal, Json.decodeFromString<PersonalWrite>(text), actual)
            status.copy(id = saved.id, revision = saved.revision)
        }
        store.account(part.owner, lock = true) { clearRecordingParts(part.owner, part.personal, actual) }
        return result
    }
}
