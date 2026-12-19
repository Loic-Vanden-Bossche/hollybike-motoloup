package hollybike.api.types.websocket

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
@SerialName("WaitlistNotification")
data class WaitlistNotification(val id: Int, val name: String, val message: String, val deadline: Long) :
    NotificationBody(0)
