package hollybike.api.services.notifications

import hollybike.api.json
import hollybike.api.services.expireRecordingParts
import hollybike.api.services.club.selectionAlerts
import hollybike.api.services.group.clearExpiredIncidents
import hollybike.api.types.websocket.NotificationBody
import hollybike.api.types.websocket.ClubNotification
import hollybike.api.types.websocket.EventStatusUpdateNotification
import hollybike.api.types.websocket.AddedToEventNotification
import hollybike.api.types.websocket.BoardNotification
import hollybike.api.types.websocket.RideReminderNotification
import hollybike.api.types.websocket.WaitlistNotification
import hollybike.api.types.websocket.NewEventNotification
import hollybike.api.types.websocket.UpdateEventNotification
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection
import java.time.*

internal enum class PushSendResult { Success, InvalidToken, Failure }

private val schedules = mapOf("day" to 1440L, "hour" to 60L, "recap" to 0L)
private const val finish = "COALESCE(e.end_date_time, e.start_date_time + INTERVAL '4 hours')"
private fun Instant.utc(): LocalDateTime = LocalDateTime.ofInstant(this, ZoneOffset.UTC)

internal class Delivery(private val db: Database) {
    // Short catch-up window after a restart. The key is stable across replicas and changes
    // when the organiser reschedules. Never create reminders for historical rides.
    fun reminders(now: Instant = Instant.now()) = transaction(db) {
        val sql = connection.connection as Connection
        sql.clearExpiredIncidents()
        sql.expireRecordingParts()
        sql.selectionAlerts()
        for ((kind, minutes) in schedules) {
            val at = now.plusSeconds(minutes * 60)
            val date = if (kind == "recap") finish else "e.start_date_time"
            val status = if (kind == "recap") "e.status IN (2,4,5)" else "e.status=2"
            sql.prepareStatement("""
                SELECT e.id_event, e.name, $date, p."user" FROM events e
                JOIN event_participations p ON p.event=e.id_event AND p.is_joined
                JOIN users u ON u.id_user=p."user" AND u.association=e.association AND u.status=1
                WHERE $status AND $date>? AND $date<=?
                ORDER BY e.id_event,p."user"
            """).use {
                it.setObject(1, at.minusSeconds(900).utc())
                it.setObject(2, at.utc())
                it.executeQuery().use { r ->
                    while (r.next()) {
                        val event = r.getInt(1)
                        val time = r.getObject(3, LocalDateTime::class.java).toInstant(ZoneOffset.UTC).toEpochMilli()
                        sql.insertNotice(r.getInt(4), RideReminderNotification(event, r.getString(2), kind, time), "$kind/$event/$time")
                    }
                }
            }
        }
    }

    private data class Job(val id: Int, val device: Int, val attempt: Int, val token: String, val payload: PushPayload?)

    // The lease only covers one device. Never hold the SQL connection while waiting on Firebase.
    private fun claim(now: Instant): Job? = transaction(db) {
        val sql = connection.connection as Connection
        sql.prepareStatement("""
            WITH candidate AS (
                SELECT notice,device FROM notification_outbox WHERE ready_at<=?
                ORDER BY ready_at,notice,device LIMIT 1 FOR UPDATE SKIP LOCKED
            ), job AS (
                UPDATE notification_outbox o SET ready_at=?, attempts=attempts+1
                FROM candidate c WHERE o.notice=c.notice AND o.device=c.device RETURNING o.*
            )
            SELECT j.*,d.token,d.presentation_id,n.data,n.receipt,n.creation,n."user",p.settings,
                (NOT n.seen AND d.active AND d."user"=n."user" AND u.status=1
                 AND EXISTS(SELECT 1 FROM tokens WHERE "user"=n."user" AND device=d.device_id)) AS eligible
            FROM job j JOIN notifications n ON j.notice=n.id_notification
            JOIN notification_device_tokens d ON j.device=d.id_notification_device_token
            JOIN users u ON u.id_user=n."user"
            LEFT JOIN notification_preferences p ON p.member=n."user"
        """).use {
            it.setObject(1, now.atOffset(ZoneOffset.UTC))
            it.setObject(2, now.plusSeconds(180).atOffset(ZoneOffset.UTC))
            it.executeQuery().use { r ->
                if (!r.next()) return@transaction null
                val attempt = r.getInt("attempts")
                val payload = if (!r.getBoolean("eligible") || attempt > 6) null else try {
                    sql.preparePush(
                        now, r.getObject("creation", LocalDateTime::class.java).toInstant(ZoneOffset.UTC),
                        r.getInt("user"), json.decodeFromString<NotificationBody>(r.getString("data")),
                        r.getString("settings").settings(), r.getString("receipt"), r.getString("presentation_id")
                    )
                } catch (_: IllegalArgumentException) { null }
                Job(r.getInt("notice"), r.getInt("device"), attempt, r.getString("token"), payload)
            }
        }
    }

    private fun Connection.preparePush(
        now: Instant, created: Instant, member: Int, body: NotificationBody, settings: AlertSettings,
        receipt: String, presentationId: String?,
    ): PushPayload? {
        val notice = body.describe()
        if (!settings.allows(notice.category, created) || !settings.allows(notice.category, now)) return null
        val lifetime = if (body is BoardNotification) 900L else when (notice.category) {
            "hour", "day", "weather" -> 900L
            "registration" -> 3600L
            else -> 86400L
        }
        val expires = minOf(
            created.plusSeconds(lifetime).toEpochMilli(),
            notice.due ?: Long.MAX_VALUE,
            notice.departure ?: Long.MAX_VALUE,
        )
        val ttl = expires - now.toEpochMilli()
        if (ttl <= 0) return null
        if (notice.event != null) {
            prepareStatement("""
                SELECT e.status,e.start_date_time,$finish,p.is_joined,w.deadline,g.board_muted
                FROM events e JOIN users u ON u.association=e.association AND u.id_user=?
                LEFT JOIN event_participations p ON p.event=e.id_event AND p."user"=u.id_user
                LEFT JOIN event_ride_members g ON g.participation=p.id_participation
                LEFT JOIN event_waitlist w ON w.event=e.id_event AND w.member=u.id_user
                WHERE e.id_event=?
            """).use {
                it.setInt(1, member)
                it.setInt(2, notice.event)
                it.executeQuery().use { r ->
                    if (!r.next()) return null
                    val status = r.getInt(1)
                    val joined = r.getBoolean(4)
                    fun time(i: Int) = r.getObject(i, LocalDateTime::class.java).toInstant(ZoneOffset.UTC).toEpochMilli()
                    when (body) {
                        is ClubNotification -> if (status != 2 || time(2) != notice.departure || time(2) < now.toEpochMilli()) return null
                        is BoardNotification -> if (!joined || (body.kind != "extension" && r.getBoolean(6)) || status !in setOf(2, 5) ||
                            time(3) <= now.toEpochMilli()) return null
                        is RideReminderNotification -> {
                            if (!joined) return null
                            if (body.kind == "recap") {
                                if (status !in setOf(2,4,5) || time(3) != body.at) return null
                            } else if (status != 2 || time(2) != body.at) return null
                        }
                        is WaitlistNotification -> if (status != 2 || r.getLong(5) != body.deadline) return null
                        is EventStatusUpdateNotification -> if (status != body.status.value) return null
                        is AddedToEventNotification -> if (!joined || status == 3) return null
                        is NewEventNotification, is UpdateEventNotification ->
                            if (status != 2 || time(2) != notice.departure || time(2) < now.toEpochMilli()) return null
                        else -> Unit
                    }
                }
            }
        }
        return PushPayload(body, receipt, ttl, now, presentationId, settings.discreet, notice)
    }

    fun deliver(
        now: Instant = Instant.now(),
        send: (String, Int, PushPayload) -> PushSendResult,
    ): Boolean {
        val job = claim(now) ?: return false
        val result = if (job.payload == null) PushSendResult.Success else try {
            send(job.token, job.id, job.payload)
        } catch (_: java.io.IOException) { PushSendResult.Failure }
        transaction(db) {
            val sql = connection.connection as Connection
            if (result == PushSendResult.InvalidToken) {
                sql.prepareStatement("""
                    UPDATE notification_device_tokens SET active=false,presentation_id=NULL,updated_at=now()
                    WHERE id_notification_device_token=? AND token=?
                """).use {
                    it.setInt(1, job.device)
                    it.setString(2, job.token)
                    it.executeUpdate()
                }
            }
            val retry = result == PushSendResult.Failure && job.attempt < 6
            val action = if (retry) "UPDATE notification_outbox SET ready_at=?" else "DELETE FROM notification_outbox"
            sql.prepareStatement("$action WHERE notice=? AND device=? AND attempts=?").use {
                var i = 1
                if (retry) it.setObject(i++, now.plusSeconds(30L shl (job.attempt - 1)).atOffset(ZoneOffset.UTC))
                it.setInt(i++, job.id)
                it.setInt(i++, job.device)
                it.setInt(i, job.attempt)
                it.executeUpdate()
            }
        }
        return true
    }
}
