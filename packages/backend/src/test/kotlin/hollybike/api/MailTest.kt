package hollybike.api

import hollybike.api.services.auth.passwordResetUrl
import hollybike.api.utils.MailSender
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import java.security.cert.CertificateException

class MailTest : FunSpec({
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
