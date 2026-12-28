package hollybike.api.services.notifications

import com.google.firebase.messaging.AndroidConfig
import com.google.firebase.messaging.AndroidNotification
import com.google.firebase.messaging.Message
import com.google.firebase.messaging.Notification
import hollybike.api.json
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.websocket.*
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.time.Instant

// Legacy delivery includes both a notification and data. Bound both copies,
// replace control characters and never cut a surrogate pair in half.
private val lineBreaks = Regex("[\\p{Cc}\\p{Zl}\\p{Zp}]+")
private fun String.pushText(limit: Int) =
    take(limit).dropLastWhile { it.isHighSurrogate() }.replace(lineBreaks, " ").trim()

internal class PushPayload(
    source: NotificationBody,
    private val receipt: String,
    private val ttl: Long,
    now: Instant,
    private val presentationId: String?,
    private val discreet: Boolean,
    notice: Notice = source.describe(),
) {
    val title = if (discreet) "HollyBike" else notice.title.pushText(120).ifBlank { "HollyBike" }
    val eventId = notice.event.takeUnless { discreet }
    private val body = if (discreet) "Vous avez une nouvelle notification." else notice.body.pushText(240)
    private val category = notice.category
    private val due = notice.due.takeUnless { discreet }
    private val departure = notice.departure.takeUnless { discreet }
    private val type = if (discreet) "Notification" else
        json.encodeToJsonElement(NotificationBody.serializer(), source).jsonObject.getValue("type").jsonPrimitive.content
    private val urgent = when (source) {
        is BoardNotification -> source.kind == "incident"
        is WaitlistNotification, is RemovedFromEventNotification, is DeleteEventNotification -> true
        is EventStatusUpdateNotification -> source.status in setOf(
            EEventStatus.Pending, EEventStatus.Cancelled, EEventStatus.Now,
        )
        is UpdateEventNotification -> source.start.toEpochMilliseconds() <= now.plusSeconds(86400).toEpochMilli()
        is RideReminderNotification -> category == "hour" || category == "weather"
        else -> false
    }

    @Suppress("DEPRECATION") // Older installations can still have an FCM registration token.
    fun message(token: String, notificationId: Int): Message {
        val android = AndroidConfig.builder()
            .setTtl(ttl)
            .setPriority(if (urgent) AndroidConfig.Priority.HIGH else AndroidConfig.Priority.NORMAL)
        val message = Message.builder()
            .putData("type", type)
            .putData("notification_id", notificationId.toString())
            .putData("title", title)
            .putData("body", body)
            .putData("target", if (eventId == null) "notifications_inbox" else "event_details")
            .putData("receipt", receipt)
            .putData("category", category)
            .putData("discreet", discreet.toString())
        eventId?.let { message.putData("event_id", it.toString()) }

        if (presentationId != null) {
            // Only a session that registered a local renderer can handle data-only
            // messages. An FCM notification here would cause a second system card.
            // These Android clients use FirebaseMessaging.onRegistered (installation id).
            message.setFid(token).putData("presentation_id", presentationId)
            due?.let { message.putData("due", it.toString()) }
            departure?.let { message.putData("departure", it.toString()) }
        } else {
            message.setToken(token)
            android.setNotification(
                AndroidNotification.builder()
                    .setChannelId("rides_$category")
                    .setTag("ride_$notificationId")
                    .setIcon("ic_stat_hollybike")
                    .setColor(if (urgent && !discreet) "#D75A19" else "#006857")
                    .setVisibility(AndroidNotification.Visibility.PRIVATE)
                    .build()
            )
            message.setNotification(Notification.builder().setTitle(title).setBody(body).build())
        }
        return message.setAndroidConfig(android.build()).build()
    }
}
