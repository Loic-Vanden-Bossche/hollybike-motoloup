package hollybike.api

import com.google.api.client.json.gson.GsonFactory
import hollybike.api.services.notifications.PushPayload
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.notification.TNotificationDeviceTokenUpsert
import hollybike.api.types.websocket.*
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.time.Instant

class PushNotificationTest : FunSpec({
    val now = Instant.parse("2026-07-14T08:00:00Z")
    val at = now.plusSeconds(3600).toEpochMilli()
    val presentation = "0123456789abcdef".repeat(2)
    val offer = WaitlistNotification(8, "Col du Chat", "Place disponible", at)
    val reminder = RideReminderNotification(8, "Col du Chat", "hour", at)

    // Serialize the actual Firebase Admin message locally. No credentials or network.
    fun wire(source: NotificationBody, id: String? = presentation, discreet: Boolean = false): JsonObject {
        val payload = PushPayload(source, "receipt", 120000, now, id, discreet)
        val serialized = GsonFactory.getDefaultInstance().toString(payload.message("t".repeat(512), 42))
        (serialized.encodeToByteArray().size < 4096) shouldBe true
        return json.parseToJsonElement(serialized).jsonObject
    }

    fun JsonObject.text(name: String) = getValue(name).jsonPrimitive.content
    fun JsonObject.obj(name: String) = getValue(name).jsonObject

    test("group announcements use the existing changes channel without leaking a private instruction") {
        val source = BoardNotification(8, "Col du Chat", "announcement")
        val data = wire(source).obj("data")
        data.text("category") shouldBe "changes"
        data.text("event_id") shouldBe "8"
        data.text("body") shouldBe "Une consigne vous attend dans les messages du groupe."
        val hidden = wire(source, discreet = true).obj("data")
        hidden.containsKey("event_id") shouldBe false
        hidden.text("title") shouldBe "HollyBike"
    }

    test("older Android versions receive an automatic private card on the existing channel") {
        val device = json.decodeFromString<TNotificationDeviceTokenUpsert>(
            """{"device_id":"test","platform":"android","token":"fake"}"""
        )
        device.presentationId shouldBe null
        val message = wire(offer, device.presentationId)
        message.containsKey("token") shouldBe true
        message.containsKey("fid") shouldBe false
        val data = message.obj("data")
        data.containsKey("presentation_id") shouldBe false
        message.obj("notification").text("title") shouldBe offer.name
        message.obj("notification").text("body") shouldBe data.text("body")
        val android = message.obj("android")
        android.text("priority") shouldBe "high"
        android.text("ttl") shouldBe "120s"
        val card = android.obj("notification")
        card.text("channel_id") shouldBe "rides_registration"
        card.text("tag") shouldBe "ride_42"
        card.text("icon") shouldBe "ic_stat_hollybike"
        card.text("visibility") shouldBe "private"
        card.text("color") shouldBe "#D75A19"
    }

    test("opt-in is data only and includes applicable deadlines as milliseconds") {
        val device = json.decodeFromString<TNotificationDeviceTokenUpsert>(
            """{"device_id":"test","platform":"android","token":"fake","presentation_id":"$presentation"}"""
        )
        val message = wire(offer, device.presentationId)
        message.containsKey("fid") shouldBe true
        message.containsKey("token") shouldBe false
        message.containsKey("notification") shouldBe false
        message.obj("android").containsKey("notification") shouldBe false
        val data = message.obj("data")
        data.text("presentation_id") shouldBe presentation
        data.text("discreet") shouldBe "false"
        data.text("type") shouldBe "WaitlistNotification"
        data.text("notification_id") shouldBe "42"
        data.text("receipt") shouldBe "receipt"
        data.text("event_id") shouldBe "8"
        data.text("target") shouldBe "event_details"
        data.text("due") shouldBe at.toString()
        data.containsKey("departure") shouldBe false
        val hour = wire(reminder).obj("data")
        hour.text("departure") shouldBe at.toString()
        hour.containsKey("due") shouldBe false
    }

    test("weather uses a distinct channel, the scheduled ride and the same private presentation") {
        val weather = reminder.copy(kind = "weather", forecast = "Départ · orage. Prévisions Open-Meteo.")
        val message = wire(weather)
        val data = message.obj("data")
        data.text("type") shouldBe "RideReminderNotification"
        data.text("category") shouldBe "weather"
        data.text("body") shouldBe weather.forecast
        data.text("event_id") shouldBe "8"
        data.text("departure") shouldBe at.toString()
        message.obj("android").text("priority") shouldBe "high"
        wire(weather, null).obj("android").obj("notification").text("channel_id") shouldBe "rides_weather"
        wire(weather, discreet = true).toString().contains("orage") shouldBe false
    }

    test("discreet delivery hides ride, deadlines and exact type in both rendering modes") {
        for (source in listOf(offer, reminder)) {
            for (id in listOf(null, presentation)) {
                val message = wire(source, id, discreet = true)
                val data = message.obj("data")
                data.text("discreet") shouldBe "true"
                data.text("title") shouldBe "HollyBike"
                data.text("type") shouldBe "Notification"
                data.text("target") shouldBe "notifications_inbox"
                data.text("receipt") shouldBe "receipt"
                data.text("category") shouldBe if (source == offer) "registration" else "hour"
                data.keys.intersect(setOf("event_id", "due", "departure")) shouldBe emptySet<String>()
                message.toString().contains(offer.name) shouldBe false
                message.toString().contains(at.toString()) shouldBe false
            }
        }
    }

    test("time-sensitive changes use high priority while news, recaps and early reminders stay normal") {
        val change = UpdateEventNotification(
            8, offer.name, start = kotlin.time.Instant.fromEpochMilliseconds(at), ownerId = 2, ownerName = "Camille"
        )
        val cancellation = EventStatusUpdateNotification(
            8, offer.name, status = EEventStatus.Cancelled, oldStatus = EEventStatus.Scheduled
        )
        for (source in listOf(reminder, offer, cancellation, change, DeleteEventNotification(offer.name))) {
            wire(source).obj("android").text("priority") shouldBe "high"
        }
        for (source in listOf(
            change.copy(start = kotlin.time.Instant.fromEpochMilliseconds(at + 86400000)),
            reminder.copy(kind = "day"), reminder.copy(kind = "recap"), AddedToEventNotification(8, offer.name)
        )) {
            wire(source).obj("android").text("priority") shouldBe "normal"
        }
    }

    test("UTF-8 bounds also hold with duplicated text and a supplementary character at the cut") {
        val title = "山".repeat(119) + "🏍️"
        val news = NewEventNotification(
            8, title, start = kotlin.time.Instant.fromEpochMilliseconds(at),
            ownerId = 2, ownerName = "\n".repeat(5) + "山".repeat(300)
        )
        val data = wire(news, null).obj("data")
        data.text("title") shouldBe "山".repeat(119)
        data.text("body").contains('\n') shouldBe false
    }
})
