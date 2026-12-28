package hollybike.api

import hollybike.api.services.auth.passwordResetUrl
import hollybike.api.types.association.ClubBrand
import hollybike.api.types.association.withPalette
import hollybike.api.utils.MailSender
import hollybike.api.utils.invitationHtml
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import java.security.cert.CertificateException

class MailTest : FunSpec({
    test("default and custom clubs retain their own button contrast and invitation appearance") {
        fun mail(brand: ClubBrand) = invitationHtml("https://example.org", "Club", "Alice", brand, true)
        val default = ClubBrand().withPalette()
        default shouldBe ClubBrand()
        val original = mail(default)
        original.contains("background:#0a151c;color:#ecf7f6") shouldBe true
        original.contains("background:#ff9456;color:#0a151c;border-radius:14px") shouldBe true
        original.contains("width=\"80\"") shouldBe true
        ClubBrand(action = "#FFDA1A").withPalette().day["action"] shouldBe "#78660c"

        val roadbook = ClubBrand(style = "roadbook").withPalette()
        roadbook.day shouldBe mapOf("accent" to "#101112", "action" to "#ffda1a", "onAction" to "#101112")
        roadbook.night shouldBe roadbook.day + ("accent" to "#ffda1a")
        val custom = mail(roadbook)
        custom.contains("background:#101112;color:#f5f2e9") shouldBe true
        custom.contains("background:#ffda1a;color:#101112;border-radius:8px") shouldBe true
        custom.contains("width=\"184\"") shouldBe true
        val modern = ClubBrand(style = "modern", accent = "#FFFFFF", action = "#123456").withPalette()
        modern.night["action"] shouldBe "#123456"
        modern.day["onAction"] shouldBe "#ffffff"
        modern.night["accent"] shouldBe "#ffffff"
        (modern.day["accent"] != "#ffffff") shouldBe true
        mail(modern).contains("background:#123456;color:#ffffff;border-radius:14px") shouldBe true
        val middleGrey = ClubBrand(style = "modern", action = "#777777").withPalette()
        middleGrey.day["onAction"] shouldBe "#000000"
    }

    test("password links use the web origin without changing the API issuer") {
        val api = ConfSecurity("test", "https://api.example.org", "test", "fixture")
        val split = api.copy(publicWebOrigin = "https://web.example.org/")
        split.passwordResetUrl("a+b@example.org", 123, "a=b") shouldBe
            "https://web.example.org/change-password?user=a%2Bb%40example.org&expire=123&token=a%3Db"
        split.domain shouldBe api.domain
        api.passwordResetUrl("a@example.org", 12, "value").substringBefore('?') shouldBe
            "https://api.example.org/change-password"
    }

    test("invalid internal relay certificate fails closed") {
        shouldThrow<CertificateException> {
            MailSender("localhost", 2525, "", "", "test@example.org", "invalid")
        }
    }
})
