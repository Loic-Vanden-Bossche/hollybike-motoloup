package hollybike.api

import hollybike.api.services.auth.passwordResetUrl
import hollybike.api.types.association.ClubBrand
import hollybike.api.types.association.decodeClubBrand
import hollybike.api.types.association.withPalette
import hollybike.api.utils.MailSender
import hollybike.api.utils.invitationHtml
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import kotlinx.serialization.json.Json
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

        val custom = ClubBrand(action = "#aa6046", accent = "#8d4558").withPalette()
        val night = custom.night
        mail(custom) shouldBe original.replace("#ff9456", night.getValue("action"))
            .replace("#55e1c3", night.getValue("accent"))
    }

    test("stored layout overrides revert to HollyBike without losing images, copy or chosen colors") {
        val noColors = decodeClubBrand("""{"style":"roadbook","night":{"action":"#ffda1a"}}""")
        noColors shouldBe ClubBrand()
        decodeClubBrand("""{"night":{"action":"#ffda1a","onAction":"#101112"}}""") shouldBe ClubBrand()
        val old = decodeClubBrand("""{
            "revision":7,"style":"modern","accent":"#FFFFFF","action":"#123456",
            "membersLabel":"Les pilotes","clubLabel":"Le local","meetup":"Vendredi soir",
            "images":{"compactLogo":"small"},"day":{"action":"#123456","onAction":"#ffffff"},
            "night":{"action":"#123456","onAction":"#ffffff"}
        }""")
        old shouldBe ClubBrand(
            revision = 7, accent = "#FFFFFF", action = "#123456", membersLabel = "Les pilotes",
            clubLabel = "Le local", meetup = "Vendredi soir", images = mapOf("compactLogo" to "small")
        ).withPalette()
        old.day.getValue("action") shouldBe "#123456"
        old.night.getValue("accent") shouldBe "#ffffff"
        old.night.getValue("action") shouldBe "#8b9cac"
        Json.encodeToString(old).contains("\"style\"") shouldBe false
        val classic = """{"revision":3,"day":{"accent":"#224466"}}"""
        decodeClubBrand(classic) shouldBe ClubBrand(revision = 3, day = mapOf("accent" to "#224466"))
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
