package hollybike.api.types.websocket

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// Keep messages, authors, votes and locations out of the outbox and push payload.
@Serializable
@SerialName("BoardNotification")
data class BoardNotification(val id: Int, val name: String, val kind: String) : NotificationBody(0)
