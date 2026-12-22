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

class MailSender(
	smtpUrl: String,
	smtpPort: Int,
	smtpUsername: String,
	smtpPassword: String,
	private val sender: String
) {
	private val mailer = MailerBuilder
		.withSMTPServerHost(smtpUrl)
		.withSMTPServerPort(smtpPort)
		.withSMTPServerUsername(smtpUsername)
		.withSMTPServerPassword(smtpPassword)
		.withTransportStrategy(TransportStrategy.SMTP_TLS)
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
		this::class.java.getResource("/mail/changepassword.html")?.readText()
			?.replace("{{USERNAME}}", username)
			?.replace("{{LINK}}", link)
			?: ""

}




internal fun invitationHtml(
	link: String, association: String, senderName: String, brand: ClubBrand, hasLogo: Boolean
): String {
	fun escape(s: String) = s.replace("&", "&amp;").replace("<", "&lt;")
		.replace(">", "&gt;").replace("\"", "&quot;").replace("'", "&#39;")

	val values = mapOf(
		"SENDER_NAME" to escape(senderName),
		"ASSOCIATION" to escape(association),
		"TAGLINE" to escape(brand.tagline),
		"LINK" to escape(link),
		"ACCENT" to (brand.night["accent"] ?: "#55e1c3"),
		"ACTION" to (brand.night["action"] ?: "#ff9456"),
		"LOGO" to if (hasLogo) """<img src="cid:club-logo" alt="" width="80" style="max-width:100%;border-radius:16px">""" else "",
	)
	val template = requireNotNull(MailSender::class.java.getResource("/mail/invitation.html")).readText()
	return Regex("""\{\{([A-Z_]+)}}""").replace(template) { values.getValue(it.groupValues[1]) }
}
