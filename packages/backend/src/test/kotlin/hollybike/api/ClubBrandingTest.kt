package hollybike.api

import hollybike.api.base.*
import hollybike.api.stores.AssociationStore
import hollybike.api.stores.UserStore
import hollybike.api.types.association.*
import hollybike.api.types.user.TUser
import hollybike.api.utils.invitationHtml
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.http.*
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import java.util.Base64

class ClubBrandingTest : IntegrationSpec({
    test("invitation uses the saved palette and escapes all user copy without expanding nested tokens") {
        val html = invitationHtml("https://example.org/?a=1&b=2", "A & B", "<sender>",
            ClubBrand(tagline = "<b>{{LINK}}</b>", night = mapOf("accent" to "#aaffee")), true)
        html.contains("cid:club-logo") shouldBe true
        html.contains("#aaffee") shouldBe true
        html.contains("A &amp; B") shouldBe true
        html.contains("&lt;b&gt;{{LINK}}&lt;/b&gt;") shouldBe true
        html.contains("&lt;sender&gt;") shouldBe true
        html.contains("a=1&amp;b=2") shouldBe true
    }

    test("club branding is scoped, versioned and reversible, including the legacy logo") {
        onPremiseTestApp { client ->
            val path = "/api/associations/" + AssociationStore.association1.id + "/branding"
            val me = "/api/associations/me/branding"
            val admin = UserStore.admin1
            suspend fun save(change: ClubBrand, user: Pair<Int, String> = admin) = client.patch(path) {
                auth(user)
                contentType(ContentType.Application.Json)
                setBody(change)
            }
            suspend fun current() = client.get(me) { auth(UserStore.user1) }.body<ClubStudio>()
            suspend fun profile() = client.get("/api/users/me") { auth(UserStore.user1) }.body<TUser>().association
            current().editable shouldBe false
            client.get(path) { auth(admin) }.body<ClubStudio>().editable shouldBe true
            client.get(path) { auth(UserStore.user3) }.status shouldBe HttpStatusCode.Forbidden
            save(ClubBrand(), UserStore.user1).status shouldBe HttpStatusCode.Forbidden
            save(ClubBrand(), UserStore.user3).status shouldBe HttpStatusCode.Forbidden
            val start = current().brand
            val picture = requireNotNull(javaClass.classLoader.getResourceAsStream("profile.jpg")).use { it.readBytes() }
            val image = "data:image/jpeg;base64," + Base64.getEncoder().encodeToString(picture)
            val slots = listOf("logo", "darkLogo", "cover", "eventCover").associateWith { image }
            val draft = ClubBrand(tagline = "  Les cols  ", website = "https://club.example", email = "club@example.org",
                about = "Deux lignes\navec une pause", action = "#000000", accent = "#FFFFFF", images = slots)
            for (bad in listOf(draft.copy(website = "javascript:alert(1)"), draft.copy(accent = "red"),
                draft.copy(email = "wrong"), draft.copy(about = "x".repeat(601)),
                draft.copy(images = mapOf("other" to image)), draft.copy(images = mapOf("logo" to "a/2/p")),
                draft.copy(images = mapOf("cover" to "data:image/jpeg;base64,AAAA")))) {
                save(bad).status shouldBe HttpStatusCode.BadRequest
            }
            current().brand shouldBe start
            save(draft, UserStore.root).status shouldBe HttpStatusCode.OK
            client.get(me) { auth(UserStore.root) }.body<ClubStudio>().brand shouldBe ClubBrand()
            val brand = current().brand
            brand.images shouldBe slots
            brand.tagline shouldBe "Les cols"
            brand.revision shouldBe 1
            brand.day["action"] shouldBe "#000000"
            brand.night["accent"] shouldBe "#ffffff"
            (brand.day["accent"] != "#ffffff") shouldBe true
            (brand.night["action"] != "#000000") shouldBe true
            val user = profile()
            (user.picture != null) shouldBe true
            (user.brand!!.images.getValue("cover").startsWith("data:")) shouldBe false
            save(draft).status shouldBe HttpStatusCode.Conflict
            val responses = coroutineScope {
                List(2) { async { save(ClubBrand(revision = 1, images = mapOf("logo" to ""))).status } }.awaitAll()
            }
            responses.toSet() shouldBe setOf(HttpStatusCode.Conflict, HttpStatusCode.OK)
            profile().picture shouldBe null
            current().brand.images shouldBe slots - "logo"
            save(ClubBrand(revision = 2, images = slots.mapValues { "" })).status shouldBe HttpStatusCode.OK
            current().brand shouldBe ClubBrand(revision = 3)
        }
    }
})
