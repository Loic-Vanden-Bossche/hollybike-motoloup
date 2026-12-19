package hollybike.api.services.rider

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.sql.Connection
import java.time.LocalDate
import java.time.format.DateTimeParseException
import java.util.Base64

@Serializable
internal data class ServiceEntry(
    val kind: String, val done: Boolean, val date: String? = null, val km: Int? = null,
    val note: String = "", val cents: Int? = null,
) {
    fun validate() {
        require(kind in setOf("oil", "tires", "chain", "brakes", "service", "inspection", "insurance"))
        require(km == null || km in 0..9999999)
        require(note.length <= 500 && '\u0000' !in note)
        require(cents == null || (done && cents in 0..99999999))
        require(date != null || (!done && km != null))
        if (date != null) {
            val day = try {
                LocalDate.parse(date)
            } catch (_: DateTimeParseException) {
                throw IllegalArgumentException()
            }
            require(day.year in 1900..2200 && (!done || day <= LocalDate.now().plusDays(1)))
        }
    }
}

@Serializable
internal data class MaintenanceChange(
    val revision: Int, val action: String, val id: Int? = null, val reading: Int? = null,
    val entry: ServiceEntry? = null, val next: ServiceEntry? = null, val invoice: String? = null,
)

@Serializable
internal data class MaintenanceRow(val id: Int, val entry: ServiceEntry, val invoice: String?)

@Serializable
internal data class MaintenanceBook(
    val bike: Int, val name: String, val revision: Int, val reading: Int?, val measured: Long?,
    val meters: Long, val rows: List<MaintenanceRow>,
)

@Serializable
internal data class MaintenanceResult(val owner: Int, val book: MaintenanceBook?)

@Serializable
internal data class Invoice(val type: String, val data: String)

internal class StaleMaintenance : RuntimeException()

// No public storage URL. Fetch the bytes only when the owner requests this exact document.
internal fun RiderStore.invoice(user: Int, bike: Int, id: Int): Invoice = account(user) {
    prepareStatement("""
        SELECT invoice_type, invoice FROM rider_maintenance m JOIN rider_bikes b ON m.bike=b.id
        WHERE b.owner=? AND b.id=? AND m.id=? AND invoice IS NOT NULL
    """).use {
        it.setInt(1, user)
        it.setInt(2, bike)
        it.setInt(3, id)
        it.executeQuery().use { r ->
            if (!r.next()) throw RiderDenied()
            Invoice(r.getString(1), Base64.getEncoder().encodeToString(r.getBytes(2)))
        }
    }
}

internal fun RiderStore.maintenance(user: Int, bike: Int?, change: MaintenanceChange? = null): MaintenanceResult =
    account(user, change != null) {
        // Lock the version and snapshot together. Only the active bike's reminders are
        // needed before departure. Solo recordings never leave the rider's phone.
        val filter = if (bike == null) "active" else "id=?"
        val lock = if (change == null) "FOR SHARE" else "FOR UPDATE"
        val id = prepareStatement("SELECT id, maintenance_revision FROM rider_bikes WHERE owner=? AND $filter $lock").use {
            it.setInt(1, user)
            if (bike != null) it.setInt(2, bike)
            it.executeQuery().use { r ->
                if (!r.next()) {
                    if (bike == null && change == null) return@account MaintenanceResult(user, null)
                    throw RiderDenied()
                }
                if (change != null && change.revision != r.getInt(2)) throw StaleMaintenance()
                r.getInt(1)
            }
        }
        if (change != null) updateMaintenance(id, change)
        val rows = prepareStatement("SELECT id, entry, invoice_type FROM rider_maintenance WHERE bike=? ORDER BY id DESC").use {
            it.setInt(1, id)
            it.executeQuery().use { r ->
                buildList {
                    while (r.next()) {
                        val entry = Json.decodeFromString<ServiceEntry>(r.getString(2))
                        if (bike != null || !entry.done) add(MaintenanceRow(r.getInt(1), entry, r.getString(3)))
                    }
                }
            }
        }
        prepareStatement("""
            SELECT brand, model, maintenance_revision, odometer_km, odometer_at,
                (SELECT SUM(j.total_distance) FROM users_journeys j
                 WHERE j."user"=b.owner AND j.rider_bike=b.id AND j.total_distance>0
                    AND (b.odometer_at IS NULL OR j.created_at>b.odometer_at))
            FROM rider_bikes b WHERE b.id=?
        """).use {
            it.setInt(1, id)
            it.executeQuery().use { r ->
                check(r.next())
                MaintenanceResult(user, MaintenanceBook(id, r.getString(1) + " " + r.getString(2),
                    r.getInt(3), r.getObject(4) as Int?, r.getTimestamp(5)?.time, r.getLong(6), rows))
            }
        }
    }

private fun Connection.updateMaintenance(bike: Int, change: MaintenanceChange) {
    val counter = change.action == "counter"
    when (change.action) {
        "counter" -> require(requireNotNull(change.reading) in 0..9999999)
        "delete" -> prepareStatement("DELETE FROM rider_maintenance WHERE bike=? AND id=?").use {
            it.setInt(1, bike)
            it.setInt(2, requireNotNull(change.id))
            if (it.executeUpdate() != 1) throw RiderDenied()
        }
        "save" -> {
            val entry = requireNotNull(change.entry)
            saveEntry(bike, change.id, entry, change.invoice)
            change.next?.let {
                require(entry.done && !it.done && it.kind == entry.kind)
                require(it.date == null || it.date > requireNotNull(entry.date))
                require(it.km == null || entry.km == null || it.km > entry.km)
                saveEntry(bike, null, it, null)
            }
        }
        else -> throw IllegalArgumentException()
    }
    val fields = if (counter) ", odometer_km=?, odometer_at=LOCALTIMESTAMP" else ""
    prepareStatement("UPDATE rider_bikes SET maintenance_revision=maintenance_revision+1$fields WHERE id=?").use {
        if (counter) it.setInt(1, requireNotNull(change.reading))
        it.setInt(if (counter) 2 else 1, bike)
        check(it.executeUpdate() == 1)
    }
}

private fun Connection.saveEntry(bike: Int, id: Int?, entry: ServiceEntry, invoice: String?) {
    entry.validate()
    // Omission preserves a document, an empty string explicitly removes it.
    val bytes = invoice?.takeIf { it.isNotEmpty() }?.let { Base64.getDecoder().decode(it) }
    val type = bytes?.let {
        require(entry.done && it.size in 8..4194304)
        when {
            it.take(5) == "%PDF-".toByteArray().toList() &&
                it.takeLast(1024).toByteArray().decodeToString().contains("%%EOF") -> "pdf"
            it[0] == (-1).toByte() && it[1] == (-40).toByte() &&
                it[it.lastIndex - 1] == (-1).toByte() && it.last() == (-39).toByte() -> "jpg"
            else -> throw IllegalArgumentException()
        }
    }
    if (id == null) {
        prepareStatement("SELECT count(*) FROM rider_maintenance WHERE bike=?").use {
            it.setInt(1, bike)
            it.executeQuery().use { r -> r.next(); require(r.getInt(1) < 1000) }
        }
    }
    val sql = if (id == null) "INSERT INTO rider_maintenance(entry,invoice_type,invoice,bike) VALUES (?,?,?,?)"
        else "UPDATE rider_maintenance SET entry=?" +
            (if (invoice != null) ",invoice_type=?,invoice=?" else "") +
            " WHERE bike=? AND id=? AND (invoice IS NULL OR ?)"
    prepareStatement(sql).use {
        var i = 1
        it.setString(i++, Json.encodeToString(entry))
        if (id == null || invoice != null) {
            it.setString(i++, type)
            it.setBytes(i++, bytes)
        }
        it.setInt(i++, bike)
        if (id != null) {
            it.setInt(i++, id)
            it.setBoolean(i, entry.done)
        }
        if (it.executeUpdate() != 1) throw RiderDenied()
    }
}
