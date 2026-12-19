package hollybike.api.services.waitlist

import hollybike.api.json
import hollybike.api.types.websocket.NotificationBody
import hollybike.api.types.websocket.WaitlistNotification
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection

internal data class PendingPush(val user: Int, val id: Int, val notice: WaitlistNotification)

internal class Waitlist(private val db: Database) {
    fun status(event: Int, user: Int, change: WaitChange?): WaitStatus = transaction(db) {
        Registration.lock(connection.connection as Connection, event)?.manage(user, change) ?: throw WaitDenied()
    }

    fun events(): List<Int> = transaction(db) {
        (connection.connection as Connection).prepareStatement("SELECT DISTINCT event FROM event_waitlist").use {
            it.executeQuery().use { r -> buildList { while (r.next()) add(r.getInt(1)) } }
        }
    }

    fun tick(event: Int): List<PendingPush> = transaction(db) {
        collectNotices(connection.connection as Connection, event)
    }
}

// Claim each notification and store it in the inbox in the same transaction. Another replica
// can poll safely, and no Firebase I/O takes place while the event row is locked.
internal fun collectNotices(sql: Connection, event: Int): List<PendingPush> {
    val seats = Registration.lock(sql, event) ?: return emptyList()
    return seats.reconcile().mapNotNull { row ->
        val deadline = row.deadline ?: return@mapNotNull null
        val reminder = row.remindAt != null && row.remindAt <= seats.now
        if (row.announced && !reminder) return@mapNotNull null
        val minutes = (deadline - seats.now + 59999) / 60000
        val message = if (row.announced) "Rappel · Il reste $minutes min pour confirmer votre place."
            else "Une place est disponible. Confirmez votre inscription dans les $minutes min."
        val notice = WaitlistNotification(event, seats.name, message, deadline)
        sql.prepareStatement("UPDATE event_waitlist SET announced=true, remind_at=? WHERE id=?").use {
            it.setObject(1, if (reminder) null else row.remindAt)
            it.setInt(2, row.id)
            it.executeUpdate()
        }
        sql.prepareStatement("""INSERT INTO notifications("user",data) VALUES (?,?) RETURNING id_notification""").use {
            it.setInt(1, row.member)
            it.setString(2, json.encodeToString<NotificationBody>(notice))
            it.executeQuery().use { r -> r.next(); PendingPush(row.member, r.getInt(1), notice) }
        }
    }
}
