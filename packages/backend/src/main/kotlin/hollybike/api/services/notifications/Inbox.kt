package hollybike.api.services.notifications

import hollybike.api.json
import hollybike.api.types.event.EEventStatus
import hollybike.api.types.websocket.*
import kotlinx.serialization.Serializable
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import java.time.*
import java.util.UUID

@Serializable
internal data class AlertSettings(
    val enabled: Boolean = true,
    val muted: Set<String> = emptySet(),
    val discreet: Boolean = false,
    val quiet: Boolean = false,
    val from: Int = 1320,
    val until: Int = 480,
    val zone: String = "Europe/Paris",
) {
    fun validate() {
        require(zone in ZoneId.getAvailableZoneIds() || zone == "UTC")
        require(from in 0..1439 && until in 0..1439 && (!quiet || from != until))
        require(muted.all { it in setOf("club", "changes", "registration", "day", "hour", "recap", "weather") })
    }

    fun allows(category: String, instant: Instant): Boolean {
        if (!enabled || category in muted) return false
        if (!quiet) return true
        val minute = instant.atZone(ZoneId.of(zone)).toLocalTime().toSecondOfDay() / 60
        return if (from < until) minute < from || minute >= until else minute >= until && minute < from
    }
}

@Serializable
internal data class Notice(
    val category: String,
    val title: String,
    val body: String,
    val event: Int?,
    val due: Long? = null,
    val departure: Long? = null,
    val screen: String? = null,
)

internal fun NotificationBody.describe(): Notice = when (this) {
    is ClubNotification -> Notice(if (event == null) "club" else "registration", title, message, event, departure = departure, screen = screen)
    is BoardNotification -> Notice("changes", name, when (kind) {
        "coordination" -> "Votre départ a changé. Consultez les regroupements à l’arrêt."
        "announcement" -> "Une consigne vous attend dans les messages du groupe."
        "stop" -> "Un appel est ouvert. À l’arrêt, indiquez votre présence au regroupement."
        "incident" -> "Une personne de votre groupe demande de l’aide. Consultez l’assistance à l’arrêt."
        "assistance" -> "La prise en charge d’un incident a changé. Consultez l’assistance à l’arrêt."
        "extension" -> "La sortie a été prolongée. Vérifiez la nouvelle heure de fin et votre partage GPS dans Groupe."
        "workshop" -> "Une nouvelle version du parcours est publiée. Téléchargez de nouveau la copie de cette étape."
        "plan" -> "Le plan B a changé. Vérifiez la version et le lieu de regroupement avant de repartir."
        else -> "Nouveau message dans le groupe de la sortie."
    }, id)
    is WaitlistNotification -> Notice("registration", name, "Une place s’est libérée. Confirmez votre inscription.", id, deadline)
    is AddedToEventNotification -> Notice("registration", name, "Votre inscription est confirmée.", id)
    is RemovedFromEventNotification -> Notice("registration", name, "Vous ne figurez plus parmi les participants.", null)
    is DeleteEventNotification -> Notice("changes", name, "L’organisateur a supprimé cette sortie.", null)
    is UpdateEventNotification -> Notice("changes", name, "Le programme a changé. Consultez les détails de la sortie.", id, departure = start.toEpochMilliseconds())
    is NewEventNotification -> Notice("club", name, "$ownerName propose une nouvelle sortie.", id, departure = start.toEpochMilliseconds())
    is EventStatusUpdateNotification -> Notice("changes", name, when (status) {
        EEventStatus.Pending -> "La sortie a été dépubliée."
        EEventStatus.Cancelled -> "La sortie est annulée."
        EEventStatus.Scheduled -> "La sortie est à nouveau programmée."
        EEventStatus.Now -> "La balade commence."
        EEventStatus.Finished -> "La balade est terminée."
    }, id.takeUnless { status == EEventStatus.Pending })
    is RideReminderNotification -> when (kind) {
        "recap" -> Notice(kind, name, "Retrouvez le bilan et partagez vos photos de la balade.", id)
        "weather" -> Notice(kind, name, requireNotNull(forecast), id, departure = at)
        "day" -> Notice(kind, name, "Départ dans 24 h. Pensez à télécharger la balade.", id, departure = at)
        else -> Notice(kind, name, "Départ dans 1 h. Retrouvez le point de rendez-vous.", id, departure = at)
    }
}

@Serializable
internal data class InboxItem(val id: Int, val created: Long, val seen: Boolean, val notice: Notice)

@Serializable
internal data class PendingOffer(val event: Int, val title: String, val due: Long)

@Serializable
internal data class InboxPage(
    val items: List<InboxItem>,
    val unread: Int,
    val through: Int,
    val next: Int?,
    val settings: AlertSettings,
    val push: Boolean,
    val weatherAlerts: Boolean,
    val offers: List<PendingOffer>? = null,
)

@Serializable
internal data class InboxChange(
    val action: String,
    val id: Int? = null,
    val through: Int? = null,
    val settings: AlertSettings? = null,
    val receipt: String? = null,
)

@Serializable
internal data class InboxResult(val event: Int?)

// Use the caller's transaction for both rows. A rollback must never leave an orphaned push.
internal fun Connection.insertNotice(member: Int, body: NotificationBody, key: String? = null): Int? {
    val id = prepareStatement("""
        INSERT INTO notifications("user",data,reminder_key,receipt)
        VALUES (?,?,?,?) ON CONFLICT DO NOTHING RETURNING id_notification
    """).use {
        it.setInt(1, member)
        it.setString(2, json.encodeToString(body))
        it.setString(3, key)
        it.setObject(4, UUID.randomUUID())
        it.executeQuery().use { r -> if (r.next()) r.getInt(1) else return null }
    }
    prepareStatement("""
        INSERT INTO notification_outbox(notice, device)
        SELECT ?,id_notification_device_token FROM notification_device_tokens
        WHERE active AND "user"=?
    """).use {
        it.setInt(1, id)
        it.setInt(2, member)
        it.executeUpdate()
    }
    return id
}

internal fun String?.settings() = this?.let { json.decodeFromString<AlertSettings>(it) } ?: AlertSettings()

internal class Inbox(private val db: Database, private val push: Boolean, private val weatherAlerts: Boolean = false) {
    fun page(member: Int, before: Int?, unreadOnly: Boolean, summary: Boolean, offers: Boolean = false): InboxPage = transaction(db) {
        val sql = connection.connection as Connection
        val (unread, through, settings) = sql.prepareStatement("""
            SELECT (SELECT count(*) FROM notifications WHERE "user"=? AND NOT seen),
                   (SELECT max(id_notification) FROM notifications WHERE "user"=?),
                   (SELECT settings FROM notification_preferences WHERE member=?)
        """).use {
            for (i in 1..3) it.setInt(i, member)
            it.executeQuery().use { r -> r.next(); Triple(r.getInt(1), r.getInt(2), r.getString(3).settings()) }
        }
        val items = if (summary) emptyList() else sql.prepareStatement("""
            SELECT id_notification, creation, seen, data FROM notifications
            WHERE "user"=? AND id_notification<=? AND (NOT ? OR NOT seen)
            ORDER BY id_notification DESC LIMIT 31
        """).use {
            it.setInt(1, member)
            it.setInt(2, before?.let { cursor -> minOf(through, cursor - 1) } ?: through)
            it.setBoolean(3, unreadOnly)
            it.executeQuery().use { r -> buildList {
                while (r.next()) add(InboxItem(
                    r.getInt(1), r.getObject(2, LocalDateTime::class.java).toInstant(ZoneOffset.UTC).toEpochMilli(),
                    r.getBoolean(3), json.decodeFromString<NotificationBody>(r.getString(4)).describe()
                ))
            } }
        }
        // An offer belongs to the rider, independently of notification delivery,
        // pagination and read receipts. A refusal removes the waitlist row.
        val outstanding = if (!offers || summary) null else sql.prepareStatement("""
            SELECT w.event, e.name, w.deadline FROM event_waitlist w
            JOIN events e ON e.id_event=w.event
            JOIN users u ON u.id_user=w.member AND u.association=e.association
            WHERE w.member=? AND e.status=? AND w.deadline>?
              AND e.start_date_time > (CURRENT_TIMESTAMP AT TIME ZONE 'UTC')
            ORDER BY w.deadline, w.event
        """).use {
            it.setInt(1, member)
            it.setInt(2, EEventStatus.Scheduled.value)
            it.setLong(3, Instant.now().toEpochMilli())
            it.executeQuery().use { r -> buildList<PendingOffer> {
                while (r.next()) add(PendingOffer(r.getInt(1), r.getString(2), r.getLong(3)))
            } }
        }
        InboxPage(items.take(30), unread, through, if (items.size > 30) items[29].id else null, settings, push, weatherAlerts, outstanding)
    }

    fun change(member: Int, change: InboxChange): InboxResult? = transaction(db) {
        val sql = connection.connection as Connection
        when (change.action) {
            "settings" -> {
                val settings = requireNotNull(change.settings)
                settings.validate()
                sql.prepareStatement("""
                    INSERT INTO notification_preferences(member,settings) VALUES (?,?)
                    ON CONFLICT (member) DO UPDATE SET settings=EXCLUDED.settings
                """).use {
                    it.setInt(1, member)
                    it.setString(2, json.encodeToString(settings))
                    it.executeUpdate()
                }
            }
            "all" -> sql.prepareStatement("""
                UPDATE notifications SET seen=true WHERE "user"=? AND NOT seen AND id_notification<=?
            """).use {
                it.setInt(1, member)
                it.setInt(2, requireNotNull(change.through))
                it.executeUpdate()
            }
            "verify" -> {
                require(!change.receipt.isNullOrBlank())
                return@transaction sql.prepareStatement("""
                    SELECT data FROM notifications WHERE "user"=? AND id_notification=? AND receipt::text=? AND NOT seen
                """).use {
                    it.setInt(1, member)
                    it.setInt(2, requireNotNull(change.id))
                    it.setString(3, change.receipt)
                    it.executeQuery().use { r ->
                        if (!r.next()) null else InboxResult(json.decodeFromString<NotificationBody>(r.getString(1)).describe().event)
                    }
                }
            }
            "open", "read", "unread" -> {
                // A push tap must match the signed-in account AND the originating installation's server.
                val open = change.action == "open"
                if (open) require(!change.receipt.isNullOrBlank())
                return@transaction sql.prepareStatement("""
                    UPDATE notifications SET seen=? WHERE "user"=? AND id_notification=?
                    AND (NOT ? OR receipt::text=?) RETURNING data
                """).use {
                    it.setBoolean(1, change.action != "unread")
                    it.setInt(2, member)
                    it.setInt(3, requireNotNull(change.id))
                    it.setBoolean(4, open)
                    it.setString(5, change.receipt)
                    it.executeQuery().use { r ->
                        if (!r.next()) null else InboxResult(json.decodeFromString<NotificationBody>(r.getString(1)).describe().event)
                    }
                }
            }
            else -> throw IllegalArgumentException()
        }
        InboxResult(null)
    }
}
