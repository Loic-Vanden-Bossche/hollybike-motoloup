package hollybike.api.types.websocket

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
@SerialName("ClubNotification")
data class ClubNotification(
    val title: String, val message: String, val event: Int? = null, val departure: Long? = null,
    val screen: String? = null,
) : NotificationBody(0)
