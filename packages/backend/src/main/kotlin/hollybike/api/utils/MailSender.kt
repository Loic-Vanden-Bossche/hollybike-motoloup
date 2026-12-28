/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.utils

import org.simplejavamail.api.mailer.config.TransportStrategy
import hollybike.api.types.association.ClubBrand
import jakarta.mail.Message
import org.simplejavamail.api.email.Recipient
import org.simplejavamail.email.EmailBuilder
import org.simplejavamail.mailer.MailerBuilder
import java.util.concurrent.CompletableFuture
import java.security.KeyStore
import java.security.cert.CertificateFactory
import javax.net.ssl.SSLContext
import javax.net.ssl.TrustManagerFactory

class MailSender(
	smtpUrl: String,
	smtpPort: Int,
	smtpUsername: String,
	smtpPassword: String,
	private val sender: String,
	caPem: String? = null
) {
	private val mailer = MailerBuilder
		.withSMTPServerHost(smtpUrl)
		.withSMTPServerPort(smtpPort)
		.withTransportStrategy(TransportStrategy.SMTP_TLS)
		.apply {
			if (smtpUsername.isNotBlank()) {
				withSMTPServerUsername(smtpUsername)
				withSMTPServerPassword(smtpPassword)
			}
			if (caPem != null) {
				// Scope trust to this SMTP session. Keep hostname verification enabled.
				val ca = CertificateFactory.getInstance("X.509").generateCertificate(caPem.byteInputStream())
				val store = KeyStore.getInstance(KeyStore.getDefaultType()).apply {
					load(null, null)
					setCertificateEntry("smtp", ca)
				}
				val managers = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm())
				managers.init(store)
				val tls = SSLContext.getInstance("TLS").apply { init(null, managers.trustManagers, null) }
				withCustomSSLFactoryInstance(tls.socketFactory)
				withProperty("mail.smtp.starttls.required", "true")
				verifyingServerIdentity(true)
			}
		}
		.buildMailer()

	fun linkMail(
		link: String, dest: String, association: String, senderName: String, brand: ClubBrand, logo: ByteArray?
	): CompletableFuture<Void> {
		EmailBuilder.startingBlank()
			.from(sender)
			.withRecipients(Recipient(null, dest, Message.RecipientType.TO, null))
			.withSubject("Invitation à rejoindre votre club sur HollyBike")
			.withHTMLText(invitationHtml(link, association, senderName, brand, logo != null))
			.apply {
				if (logo != null) {
					val mime = if (logo.first() == 0x89.toByte()) "image/png" else "image/jpeg"
					withEmbeddedImage("club-logo", logo, mime)
				}
			}
			.buildEmail()
			.let {
				return mailer.sendMail(it)
			}
	}

	fun passwordMail(link: String, username: String, dest: String): CompletableFuture<Void> {
		EmailBuilder.startingBlank()
			.from(sender)
			.withRecipients(Recipient(null, dest, Message.RecipientType.TO, null))
			.withSubject("Demande de changement de mot de passe")
			.withHTMLText(htmlChange(link, username))
			.buildEmail()
			.let {
				return mailer.sendMail(it)
			}
	}

	private fun htmlChange(link: String, username: String): String =
		requireNotNull(MailSender::class.java.getResource("/mail/changepassword.html")).readText()
			.replace("{{LINK}}", escape(link))
			.replace("{{USERNAME}}", escape(username))
}

private fun escape(s: String) = s.replace("&", "&amp;").replace("<", "&lt;")
		.replace(">", "&gt;").replace("\"", "&quot;").replace("'", "&#39;")

internal fun invitationHtml(
	link: String, association: String, senderName: String, brand: ClubBrand, hasLogo: Boolean
): String {
	val custom = !brand.style.isNullOrEmpty()
	val roadbook = brand.style == "roadbook"
	val logoWidth = if (custom) 184 else 80
	val logoRadius = if (custom) 0 else 16
	val values = mapOf(
		"SENDER_NAME" to escape(senderName),
		"ASSOCIATION" to escape(association),
		"TAGLINE" to escape(brand.tagline),
		"LINK" to escape(link),
		"ACCENT" to (brand.night["accent"] ?: "#55e1c3"),
		"ACTION" to (brand.night["action"] ?: "#ff9456"),
		"ON_ACTION" to (brand.night["onAction"] ?: "#0a151c"),
		"BASE" to if (custom) "#101112" else "#0a151c",
		"PANEL" to if (custom) "#232425" else "#13252e",
		"INK" to if (custom) "#f5f2e9" else "#ecf7f6",
		"MUTED" to if (custom) "#d5d3cd" else "#c8dedd",
		"LINE" to if (custom) "#666763" else "#354e59",
		"PANEL_RADIUS" to if (roadbook) "8px" else "22px",
		"BUTTON_RADIUS" to if (roadbook) "8px" else "14px",
		"LOGO" to if (hasLogo) """<img src="cid:club-logo" alt="" width="$logoWidth" style="max-width:100%;border-radius:${logoRadius}px">""" else "",
	)
	val template = requireNotNull(MailSender::class.java.getResource("/mail/invitation.html")).readText()
	return Regex("""\{\{([A-Z_]+)}}""").replace(template) { values.getValue(it.groupValues[1]) }
}
