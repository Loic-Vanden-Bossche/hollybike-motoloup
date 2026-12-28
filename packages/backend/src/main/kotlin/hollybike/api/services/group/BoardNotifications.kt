package hollybike.api.services.group

import hollybike.api.services.notifications.insertNotice
import hollybike.api.types.websocket.BoardNotification
import java.sql.Connection

internal fun notifyBoard(sql: Connection, event: Int, recipients: Collection<Int>, kind: String) {
    if (recipients.isEmpty()) return
    val title = sql.prepareStatement("SELECT name FROM events WHERE id_event=?").use {
        it.setInt(1, event)
        it.executeQuery().use { rows -> if (rows.next()) rows.getString(1) else return }
    }
    val notice = BoardNotification(event, title, kind)
    recipients.distinct().forEach { sql.insertNotice(it, notice) }
}
