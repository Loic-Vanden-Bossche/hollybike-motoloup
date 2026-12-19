/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and LoÃ¯c Vanden Bossche
*/
package hollybike.api.services

import com.google.auth.oauth2.GoogleCredentials
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingException
import com.google.firebase.messaging.Message
import com.google.firebase.messaging.MessagingErrorCode
import com.google.firebase.messaging.Notification as FirebaseNotification
import com.google.firebase.messaging.AndroidConfig
import com.google.firebase.messaging.AndroidNotification
import hollybike.api.services.notifications.*
import java.sql.Connection
import hollybike.api.repository.Notification
import hollybike.api.repository.NotificationDeviceToken
import hollybike.api.repository.NotificationDeviceTokens
import hollybike.api.repository.Notifications
import hollybike.api.repository.User
import hollybike.api.repository.Users
import hollybike.api.types.notification.TNotificationDeviceTokenUpsert
import hollybike.api.types.user.EUserScope
import hollybike.api.types.user.EUserStatus
import hollybike.api.types.websocket.NotificationBody
import hollybike.api.utils.search.SearchParam
import hollybike.api.utils.search.applyParam
import org.jetbrains.exposed.v1.core.Op
import org.jetbrains.exposed.v1.core.and
import org.jetbrains.exposed.v1.core.eq
import org.jetbrains.exposed.v1.core.isNull
import org.jetbrains.exposed.v1.core.neq
import org.jetbrains.exposed.v1.dao.load
import org.jetbrains.exposed.v1.dao.with
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.andWhere
import org.jetbrains.exposed.v1.jdbc.selectAll
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import org.jetbrains.exposed.v1.jdbc.update
import org.slf4j.Logger
import java.io.ByteArrayInputStream
import kotlin.time.Clock

class NotificationService(
	private val db: Database,
	private val logger: Logger,
	isCloud: Boolean,
	firebaseAdminCredentialsJson: String?,
) {
	private val pushTransport = createTransport(isCloud, firebaseAdminCredentialsJson)

	private fun createTransport(
		isCloud: Boolean,
		credentialsJson: String?,
	): NotificationPushTransport {
		if (!isCloud) {
			logger.info("Push notifications disabled: running in on-premise mode")
			return NoopPushTransport
		}

		if (credentialsJson.isNullOrBlank()) {
			logger.warn("Push notifications disabled: FIREBASE_ADMIN_CREDENTIALS_JSON is missing")
			return NoopPushTransport
		}

		val messaging = runCatching {
			createFirebaseMessaging(credentialsJson)
		}.onFailure {
			logger.warn("Push notifications disabled: unable to initialize Firebase Admin")
		}.getOrNull()

		return if (messaging == null) {
			NoopPushTransport
		} else {
			logger.info("Push notifications enabled with Firebase Admin")
			FcmPushTransport(messaging, logger)
		}
	}

	private fun createFirebaseMessaging(credentialsJson: String): FirebaseMessaging {
		val app = synchronized(firebaseLock) {
			FirebaseApp.getApps().firstOrNull { it.name == firebaseAppName } ?: run {
				val credentials = GoogleCredentials.fromStream(
					ByteArrayInputStream(credentialsJson.toByteArray()),
				)
				FirebaseApp.initializeApp(
					FirebaseOptions.builder().setCredentials(credentials).build(),
					firebaseAppName,
				)
			}
		}
		return FirebaseMessaging.getInstance(app)
	}

	internal val inbox = Inbox(db, pushTransport.isEnabled)
	internal val delivery = Delivery(db)

	internal fun deliverNext() = pushTransport.isEnabled && delivery.deliver(send = pushTransport::send)

	fun send(user: User, notification: NotificationBody) {
		transaction(db) {
			(connection.connection as Connection).insertNotice(user.id.value, notification)
		}
	}

	fun send(users: List<User>, notification: NotificationBody, caller: User) {
		transaction(db) {
			val sql = connection.connection as Connection
			users.asSequence().map { it.id.value }.distinct().filter { it != caller.id.value }.forEach {
				sql.insertNotice(it, notification)
			}
		}
	}

	fun sendToAssociation(associationId: Int, notification: NotificationBody, caller: User) {
		val users = transaction(db) {
			User.find { (Users.association eq associationId) and (Users.status neq EUserStatus.Disabled.value) }.toList()
		}
		send(users, notification, caller)
	}

	private fun authorizeGet(caller: User, target: Notification): Boolean = when (caller.scope) {
		EUserScope.Root -> true
		EUserScope.Admin -> target.user.id == caller.id
		EUserScope.User -> target.user.id == caller.id
	}

	private infix fun Notification?.getIfAllowed(caller: User): Notification? =
		this?.let { if (authorizeGet(caller, it)) this else null }

	fun getAll(caller: User, searchParam: SearchParam): List<Notification> = transaction(db) {
		val condition = when (caller.scope) {
			EUserScope.Root -> Op.nullOp()
			EUserScope.Admin -> Notifications.user eq caller.id
			EUserScope.User -> Notifications.user eq caller.id
		}
		Notification.wrapRows(
			Notifications.selectAll().applyParam(searchParam).andWhere { condition },
		).with(Notification::user).toList()
	}

	fun getAllCount(caller: User, searchParam: SearchParam): Long = transaction(db) {
		val condition = when (caller.scope) {
			EUserScope.Root -> Op.nullOp()
			EUserScope.Admin -> Notifications.user eq caller.id
			EUserScope.User -> Notifications.user eq caller.id
		}
		Notifications.selectAll().applyParam(searchParam, false).andWhere { condition }.count()
	}

	fun setAllRead(caller: User) {
		transaction(db) {
			Notifications.update({ (Notifications.seen eq false) and (Notifications.user eq caller.id) }) {
				it[Notifications.seen] = true
			}
		}
	}

	fun setNotificationSeen(notification: Notification, seen: Boolean): Notification = transaction(db) {
		notification.apply {
			this.seen = seen
		}
	}

	fun getNotificationById(caller: User, notificationId: Int) = transaction(db) {
		Notification.findById(notificationId)?.load(Notification::user, User::association) getIfAllowed caller
	}

	fun registerDeviceToken(user: User, payload: TNotificationDeviceTokenUpsert) {
		if (!pushTransport.isEnabled) {
			return
		}

		bindDevice(user, payload)
	}

	internal fun bindDevice(user: User, payload: TNotificationDeviceTokenUpsert) {
		validateTokenPayload(payload)
		val now = Clock.System.now()
		val deviceId = payload.deviceId.trim()
		val platform = payload.platform.trim().lowercase()
		val token = payload.token.trim()
		val host = payload.host?.trim()?.takeIf { it.isNotEmpty() }

		transaction(db) {
			val sql = connection.connection as Connection
			// A shared phone has a single FCM token, even when switching accounts.
			sql.prepareStatement("SELECT pg_advisory_xact_lock(hashtext(?))").use {
				it.setString(1, token)
				it.execute()
			}
			sql.prepareStatement("""SELECT 1 FROM tokens WHERE "user"=? AND device=?""").use {
				it.setInt(1, user.id.value)
				it.setString(2, deviceId)
				require(it.executeQuery().use { r -> r.next() })
			}
			NotificationDeviceTokens.update({ NotificationDeviceTokens.token eq token }) {
				it[active] = false
			}
			if (!updateDeviceTokenRow(user, deviceId, platform, host, token, now)) {
				NotificationDeviceToken.new {
					this.user = user
					this.deviceId = deviceId
					this.platform = platform
					this.token = token
					this.host = host
					this.active = true
					this.createdAt = now
					this.updatedAt = now
				}
			}
		}
	}

	fun unregisterDeviceToken(user: User, deviceId: String, platform: String, host: String?) {
		if (!pushTransport.isEnabled) {
			return
		}

		val normalizedDeviceId = deviceId.trim()
		val normalizedPlatform = platform.trim().lowercase()
		val normalizedHost = host?.trim()?.takeIf { it.isNotEmpty() }
		if (normalizedDeviceId.isEmpty() || normalizedPlatform.isEmpty()) {
			throw IllegalArgumentException("device_id and platform are required")
		}

		val now = Clock.System.now()
		transaction(db) {
			NotificationDeviceToken.find { NotificationDeviceTokens.user eq user.id }
				.filter {
					it.deviceId == normalizedDeviceId &&
						it.platform == normalizedPlatform &&
						it.host == normalizedHost
				}
				.forEach {
					it.active = false
					it.updatedAt = now
				}
		}
	}

	private fun validateTokenPayload(payload: TNotificationDeviceTokenUpsert) {
		require(payload.deviceId.length <= 40 && payload.platform.length <= 32)
		require(payload.token.length <= 512 && (payload.host?.length ?: 0) <= 512)
		if (payload.deviceId.isBlank() || payload.platform.isBlank() || payload.token.isBlank()) {
			throw IllegalArgumentException("device_id, platform and token are required")
		}
	}

	private fun updateDeviceTokenRow(
		user: User,
		deviceId: String,
		platform: String,
		host: String?,
		token: String,
		now: kotlin.time.Instant,
	): Boolean {
		val hostCondition = host?.let { NotificationDeviceTokens.host eq it } ?: NotificationDeviceTokens.host.isNull()

		val updated = NotificationDeviceTokens.update({
			(NotificationDeviceTokens.user eq user.id) and
				(NotificationDeviceTokens.deviceId eq deviceId) and
				(NotificationDeviceTokens.platform eq platform) and
				hostCondition
		}) {
			it[NotificationDeviceTokens.token] = token
			it[NotificationDeviceTokens.active] = true
			it[NotificationDeviceTokens.updatedAt] = now
		}

		return updated > 0
	}

	private interface NotificationPushTransport {
		val isEnabled: Boolean
		fun send(token: String, notificationId: Int, payload: PushPayload): PushSendResult
	}

	private object NoopPushTransport : NotificationPushTransport {
		override val isEnabled: Boolean = false
		override fun send(token: String, notificationId: Int, payload: PushPayload): PushSendResult = PushSendResult.Success
	}

	private class FcmPushTransport(
		private val firebaseMessaging: FirebaseMessaging,
		private val logger: Logger,
	) : NotificationPushTransport {
		override val isEnabled: Boolean = true

		override fun send(token: String, notificationId: Int, payload: PushPayload): PushSendResult {
			return try {
				val message = Message.builder()
					.setToken(token)
					.putData("type", payload.type)
					.putData("notification_id", notificationId.toString())
					.putData("title", payload.title)
					.putData("body", payload.body)
					.putData("target", if (payload.eventId == null) "notifications_inbox" else "event_details")
					.putData("receipt", payload.receipt)
					.putData("category", payload.category)
					.setAndroidConfig(
						AndroidConfig.builder().setTtl(payload.ttl)
							.setNotification(AndroidNotification.builder()
								.setChannelId("rides_${payload.category}")
								.setTag("ride_$notificationId")
								.build())
							.build()
					)
					.apply {
						payload.eventId?.let { putData("event_id", it.toString()) }
					}
					.setNotification(
						FirebaseNotification.builder()
							.setTitle(payload.title)
							.setBody(payload.body)
							.build(),
					)
					.build()
				firebaseMessaging.send(message)
				PushSendResult.Success
			} catch (e: FirebaseMessagingException) {
				if (
					e.messagingErrorCode == MessagingErrorCode.UNREGISTERED
				) {
					PushSendResult.InvalidToken
				} else {
					logger.warn("Unable to send notification $notificationId via FCM ({})", e.javaClass.simpleName)
					PushSendResult.Failure
				}
			} catch (e: Exception) {
				logger.warn("Unable to send notification $notificationId via FCM ({})", e.javaClass.simpleName)
				PushSendResult.Failure
			}
		}
	}

	companion object {
		private const val firebaseAppName = "hollybike-notifications"
		private val firebaseLock = Any()
	}
}
