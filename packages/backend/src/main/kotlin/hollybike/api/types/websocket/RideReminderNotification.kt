package hollybike.api.types.websocket

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
@SerialName("RideReminderNotification")
data class RideReminderNotification(
    val id: Int,
    val name: String,
    val kind: String,
    val at: Long,
    val forecast: String? = null,
) : NotificationBody(0)
