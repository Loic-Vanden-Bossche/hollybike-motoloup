/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.services.auth

import io.ktor.http.encodeURLParameter
import com.auth0.jwt.JWT
import com.auth0.jwt.algorithms.Algorithm
import de.nycode.bcrypt.hash
import de.nycode.bcrypt.verify
import hollybike.api.ConfSecurity
import hollybike.api.exceptions.*
import hollybike.api.database.lower
import hollybike.api.repository.*
import hollybike.api.services.UserService
import hollybike.api.types.association.EAssociationsStatus
import hollybike.api.types.association.brandFiles
import hollybike.api.signatureService
import hollybike.api.types.auth.*
import hollybike.api.types.user.EUserScope
import hollybike.api.types.user.EUserStatus
import hollybike.api.utils.MailSender
import hollybike.api.utils.isValidMail
import hollybike.api.utils.validPassword
import org.jetbrains.exposed.v1.dao.load
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.core.and
import org.jetbrains.exposed.v1.core.eq
import org.jetbrains.exposed.v1.core.less
import org.jetbrains.exposed.v1.core.inList
import org.jetbrains.exposed.v1.jdbc.deleteWhere
import org.jetbrains.exposed.v1.jdbc.select
import org.jetbrains.exposed.v1.jdbc.selectAll
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.nio.charset.StandardCharsets
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.*
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec
import kotlin.concurrent.schedule
import kotlin.io.encoding.Base64
import kotlin.io.encoding.ExperimentalEncodingApi
import kotlin.time.Clock
import kotlin.time.Instant
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.milliseconds

class AuthService(
	private val db: Database,
	private val conf: ConfSecurity,
	private val invitationService: InvitationService,
	private val userService: UserService,
	private val mailSender: MailSender?
) {
	private val key = SecretKeySpec(conf.secret.toByteArray(), "HmacSHA256")
	private val secureRandom = SecureRandom()
	private val refreshTokenInactivity = conf.refreshTokenInactivityMs.coerceAtLeast(1L).milliseconds

	private val timer = Timer()

	init {
		cleanToken()
		scheduleClean()
	}

	private fun scheduleClean() {
		val nextRun = Clock.System.now() + refreshTokenInactivity
		timer.schedule(Date.from(java.time.Instant.ofEpochSecond(nextRun.epochSeconds, nextRun.nanosecondsOfSecond.toLong()))) {
			cleanToken()
			scheduleClean()
		}
	}

	private fun cleanToken() {
		transaction(db) {
			Tokens.deleteWhere { Tokens.lastUse less Clock.System.now() - refreshTokenInactivity }
		}
	}

	@OptIn(ExperimentalEncodingApi::class)
	private val encoder = Base64.UrlSafe

	private fun generateJWT(email: String, scope: EUserScope) = JWT.create()
		.withAudience(conf.audience)
		.withIssuer(conf.domain)
		.withClaim("email", email)
		.withClaim("scope", scope.value)
		.withExpiresAt(Date(System.currentTimeMillis() + conf.jwtExpirationMs))
		.sign(Algorithm.HMAC256(conf.secret))

	private fun hmacSha256(value: String): ByteArray {
		val mac = Mac.getInstance("HmacSHA256")
		mac.init(key)
		return mac.doFinal(value.toByteArray(Charsets.UTF_8))
	}

	private fun constantTimeEquals(left: String, right: String): Boolean = MessageDigest.isEqual(
		left.toByteArray(StandardCharsets.UTF_8),
		right.toByteArray(StandardCharsets.UTF_8)
	)

	private fun verifyLinkSignature(
		signature: String,
		host: String,
		role: EUserScope,
		association: Int,
		invitation: Int
	): Boolean = constantTimeEquals(getLinkSignature(host, role, association, invitation), signature)

	@OptIn(ExperimentalEncodingApi::class)
	private fun getLinkSignature(host: String, role: EUserScope, association: Int, invitation: Int): String {
		val value = "$host$role$association$invitation"
		return encoder.encode(hmacSha256(value))
	}

	fun generateLink(host: String, invitation: Invitation): String {
		val sign = getLinkSignature(host, invitation.role, invitation.association.id.value, invitation.id.value)
		return "${conf.publicWebOrigin.trimEnd('/')}/invite?host=${host.encodeURLParameter()}&role=${invitation.role}" +
			"&association=${invitation.association.id}&invitation=${invitation.id.value}&verify=${sign.encodeURLParameter()}"
	}

	fun login(login: TLogin): Result<TAuthInfo> {
		return transaction(db) {
			val userRow = Users.selectAll()
				.where { lower(Users.email) eq lower(login.email) }
				.singleOrNull()
				?: return@transaction Result.failure(UserNotFoundException())

			if (!verify(login.password, Base64.Default.decode(userRow[Users.password]))) {
				return@transaction Result.failure(UserWrongPassword())
			}

			val userStatus = userRow[Users.status]
			val associationId = userRow[Users.association].value
			val associationStatus = Associations
				.selectAll()
				.where { Associations.id eq associationId }
				.single()[Associations.status]

			if (userStatus != EUserStatus.Enabled.value || associationStatus != EAssociationsStatus.Enabled.value) {
				return@transaction Result.failure(UserDisabled())
			}

			val userId = userRow[Users.id]
			val userScope = EUserScope[userRow[Users.scope]]
			val userEmail = userRow[Users.email]
			val refresh = generateRefreshToken()
			val refreshHash = hashRefreshToken(refresh)
			val device = normalizeDeviceIdForSession(login.device)

			Token.find { (Tokens.user eq userId) and (Tokens.device eq device) }.firstOrNull()
				?.apply {
					token = refreshHash
					lastUse = Clock.System.now()
				}
				?: Token.new {
					this.user = User[userId]
					this.device = device
					this.token = refreshHash
					this.lastUse = Clock.System.now()
				}

			Result.success(
				TAuthInfo(
					generateJWT(userEmail, userScope),
					refresh,
					device
				)
			)
		}
	}

	private fun normalizeDeviceIdForSession(deviceId: String?): String {
		if (deviceId.isNullOrBlank() || deviceId.length > 40) {
			return UUID.randomUUID().toString()
		}
		return deviceId
	}

	private fun sanitizeDeviceId(deviceId: String?): String? {
		if (deviceId.isNullOrBlank() || deviceId.length > 40) {
			return null
		}
		return deviceId
	}

	@OptIn(ExperimentalEncodingApi::class)
	private fun generateRefreshToken(): String {
		val bytes = ByteArray(32)
		secureRandom.nextBytes(bytes)
		return encoder.encode(bytes)
	}

	private fun hashRefreshToken(token: String): String {
		val digest = MessageDigest.getInstance("SHA-256").digest(token.toByteArray(StandardCharsets.UTF_8))
		return digest.joinToString("") { "%02x".format(it) }
	}

	private fun Invitation.matches(associationId: Int, scope: EUserScope) =
		role == scope && association.id.value == associationId && association.status == EAssociationsStatus.Enabled

	fun invitationPreview(host: String, proof: TInvitationProof): TInvitationPreview? {
		if (!verifyLinkSignature(proof.verify, host, proof.role, proof.association, proof.invitation)) return null
		return transaction(db) {
			val invitation = invitationService.availableInvitation(proof.invitation) ?: return@transaction null
			if (!invitation.matches(proof.association, proof.role)) return@transaction null
			val club = invitation.association
			val brand = club.brandFiles()
			val darkLogo = brand.images["darkLogo"]?.let { signatureService.sign(it) }
			val logo = club.picture?.let { signatureService.sign(it) } ?: darkLogo
				?: brand.images["compactLogo"]?.let { signatureService.sign(it) }
			// A logo, tagline or colors alone predate personalized sign-up screens.
			val hasIdentity = !brand.images["compactLogo"].isNullOrBlank() ||
				!brand.membersLabel.isNullOrBlank() || !brand.clubLabel.isNullOrBlank()
			val hasEffect = brand.effect != null && brand.effect != "none" && (brand.effectIntensity ?: 100) > 0
			val preview = if (hasIdentity || hasEffect) {
				TInvitationBrand(brand.tagline, brand.day, brand.night,
					darkLogo?.let { url -> mapOf("darkLogo" to url) }.orEmpty(),
					brand.effect, brand.effectIntensity)
			} else null
			TInvitationPreview(club.name, invitation.role, logo, preview)
		}
	}

	fun signup(host: String, signup: TSignup): Result<TAuthInfo> {
		if (!signup.email.isValidMail()) {
			return Result.failure(InvalidMailException())
		}
		if (!verifyLinkSignature(signup.verify, host, signup.role, signup.association, signup.invitation)) {
			return Result.failure(NotAllowedException())
		}

		signup.password.validPassword().onFailure { return Result.failure(it) }

		// A preview never reserves a place. Lock and recheck at join time, in
		// the same transaction as account creation and the usage increment.
		return transaction(db) {
			val invitation = invitationService.availableInvitation(signup.invitation, lock = true)
			if (invitation == null || !invitation.matches(signup.association, signup.role)) {
				return@transaction Result.failure(InvitationNotFoundException())
			}
			if (Users.select(Users.id).where { lower(Users.email) eq lower(signup.email) }.any()) {
				return@transaction Result.failure(UserAlreadyExists())
			}
			userService.createUser(
				signup.email,
				signup.password,
				signup.username,
				signup.association,
				signup.role
			).map { account ->
				invitation.uses += 1
				firstSession(account)
			}
		}
	}

	// Called inside the transaction that validates and consumes the approved pass.
	// The association, role and email never come from the sign-up form.
	internal fun enrollGuest(email: String, association: Int, username: String, password: String): Pair<Int, TAuthInfo> {
		if (Users.select(Users.id).where { lower(Users.email) eq lower(email) }.any()) throw UserAlreadyExists()
		val account = userService.createUser(email, password, username, association, EUserScope.User).getOrThrow()
		account.flush()
		return account.id.value to firstSession(account)
	}

	private fun firstSession(account: User): TAuthInfo {
		val refresh = generateRefreshToken()
		val deviceId = UUID.randomUUID().toString()
		Token.new {
			user = account
			token = hashRefreshToken(refresh)
			device = deviceId
			lastUse = Clock.System.now()
		}
		return TAuthInfo(generateJWT(account.email, account.scope), refresh, deviceId)
	}

	fun refreshAccessToken(refresh: TRefresh): TAuthInfo? {
		val device = sanitizeDeviceId(refresh.device) ?: return null
		if (refresh.token.isBlank()) return null
		val providedHash = hashRefreshToken(refresh.token)
		// A mobile client persists a random, single-use request ID before sending.
		// An identical retry can recover a lost response only while its successor
		// is still current. No previous token or plaintext secret is kept in SQL.
		val next = refresh.requestId?.let {
			encoder.encode(hmacSha256("hollybike:refresh:v1:$providedHash:$it:$device"))
		} ?: generateRefreshToken()
		val nextHash = hashRefreshToken(next)
		val allowed = buildList {
			add(providedHash)
			// Legacy plaintext tokens were stored in varchar(35). Never accept a digest as a bearer.
			if (refresh.token.length <= 35) add(refresh.token)
			if (refresh.requestId != null) add(nextHash)
		}
		return transaction(db) {
			val row = Tokens.selectAll()
				.where { (Tokens.device eq device) and (Tokens.token inList allowed) }
				.forUpdate().singleOrNull() ?: return@transaction null
			val session = Token.wrapRow(row)
			val user = session.user.load(User::association)
			val now = Clock.System.now()
			if (user.status != EUserStatus.Enabled || user.association.status != EAssociationsStatus.Enabled ||
				session.lastUse < now - refreshTokenInactivity
			) {
				session.delete()
				return@transaction null
			}
			if (session.token != nextHash) {
				session.token = nextHash
				session.lastUse = now
			}
			TAuthInfo(generateJWT(user.email, user.scope), next, device)
		}
	}

	@OptIn(ExperimentalEncodingApi::class)
	fun sendResetPassword(mail: String): Result<Unit> {
		val user = transaction(db) { User.find { Users.email eq mail }.firstOrNull() } ?: run {
			return Result.failure(UserNotFoundException())
		}
		val expire = Clock.System.now() + 1.days
		val expireSeconds = expire.epochSeconds
		val token = encoder.encode(hmacSha256("$mail-$expireSeconds"))
		val link = conf.passwordResetUrl(mail, expireSeconds, token)
		val sender = mailSender ?: run {
			return Result.failure(NoMailSenderException())
		}
		sender.passwordMail(link, user.username, user.email).join()
		return Result.success(Unit)
	}

	@OptIn(ExperimentalEncodingApi::class)
	fun resetPassword(mail: String, password: TResetPassword): Result<Unit> {
		password.newPassword.validPassword().onFailure {
			return Result.failure(it)
		}
		val user = transaction(db) { User.find { Users.email eq mail }.firstOrNull() } ?: run {
			return Result.failure(UserNotFoundException())
		}
		val verify = encoder.encode(hmacSha256("$mail-${password.expire}"))
		if(!constantTimeEquals(password.token, verify)) {
			return Result.failure(NotAllowedException())
		}
		if(password.newPassword != password.newPasswordConfirmation) {
			return Result.failure(UserDifferentNewPassword())
		}
		if(Instant.fromEpochSeconds(password.expire) < Clock.System.now()) {
			return Result.failure(LinkExpire())
		}
		transaction(db) {
			user.password = Base64.Default.encode(hash(password.newPassword))
			Token.find { Tokens.user eq user.id }.forEach { it.delete() }
		}
		return Result.success(Unit)
	}
}

internal fun ConfSecurity.passwordResetUrl(mail: String, expires: Long, token: String): String =
    "${publicWebOrigin.trimEnd('/')}/change-password?user=${mail.encodeURLParameter()}" +
        "&expire=$expires&token=${token.encodeURLParameter()}"
