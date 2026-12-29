package hollybike.api

import hollybike.api.base.*
import hollybike.api.stores.AssociationStore
import hollybike.api.stores.UserStore
import hollybike.api.types.association.*
import hollybike.api.types.auth.TInvitationPreview
import hollybike.api.types.auth.TInvitationProof
import hollybike.api.types.user.EUserScope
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
            val slots = listOf("logo", "darkLogo", "compactLogo", "cover", "eventCover").associateWith { image }
            val draft = ClubBrand(tagline = "  Les cols  ", website = "https://club.example", email = "club@example.org",
                about = "Deux lignes\navec une pause", action = "#000000", accent = "#FFFFFF", images = slots)
            for (bad in listOf(draft.copy(website = "javascript:alert(1)"), draft.copy(accent = "red"),
                draft.copy(style = "unknown"), draft.copy(action = "#fff"), draft.copy(membersLabel = "x".repeat(33)),
                draft.copy(clubLabel = "club\nname"), draft.copy(meetup = "x".repeat(101)),
                draft.copy(day = mapOf("onAction" to "#fff")), draft.copy(night = mapOf("accent" to "#bad")),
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

    test("club names and colors survive older editors and verified invitations without changing layout") {
        onPremiseTestApp { client ->
            val path = "/api/associations/me/branding"
            val admin = UserStore.admin1
            suspend fun save(change: ClubBrand) = client.patch(path) {
                auth(admin)
                contentType(ContentType.Application.Json)
                setBody(change)
            }
            suspend fun current() = client.get(path) { auth(UserStore.user1) }.body<ClubStudio>().brand
            val picture = requireNotNull(javaClass.classLoader.getResourceAsStream("profile.jpg")).use { it.readBytes() }
            val image = "data:image/jpeg;base64," + Base64.getEncoder().encodeToString(picture)
            val theme = ClubBrand(
                style = "roadbook", tagline = "Depuis 1986", membersLabel = "  La meute  ",
                clubLabel = "La Tanière", meetup = "Vendredi à 21 h", action = "#FFDA1A",
                website = "https://example.org", email = "test@example.org", about = "Membres",
                images = mapOf("darkLogo" to image, "compactLogo" to image, "cover" to image)
            )
            save(theme).status shouldBe HttpStatusCode.OK
            val saved = current()
            saved.membersLabel shouldBe "La meute"
            saved.style shouldBe null
            saved.day shouldBe mapOf("action" to "#78660c")
            saved.night shouldBe mapOf("action" to "#ffda1a")
            val profile = client.get("/api/users/me") { auth(UserStore.user1) }.body<TUser>()
            val memberBrand = requireNotNull(profile.association.brand)
            memberBrand.style shouldBe null
            memberBrand.day shouldBe saved.day
            memberBrand.night shouldBe saved.night
            memberBrand.images.keys shouldBe theme.images.keys
            val link = generateInvitation(client, admin)
            val proof = TInvitationProof(link["verify"]!!, link["association"]!!.toInt(),
                EUserScope.User, link["invitation"]!!.toInt())
            suspend fun preview(value: TInvitationProof) = client.post("/api/auth/invitation-preview") {
                contentType(ContentType.Application.Json)
                setBody(value)
            }
            preview(proof.copy(verify = "wrong")).status shouldBe HttpStatusCode.Gone
            val view = preview(proof).body<TInvitationPreview>()
            val invitation = requireNotNull(view.brand)
            invitation.day shouldBe saved.day
            invitation.night shouldBe saved.night
            invitation.tagline shouldBe saved.tagline
            invitation.images.keys shouldBe setOf("darkLogo")
            view.logo shouldBe invitation.images["darkLogo"]

            save(ClubBrand(revision = 1, action = "#202020")).status shouldBe HttpStatusCode.OK
            val legacyEdit = current()
            legacyEdit.style shouldBe saved.style
            legacyEdit.membersLabel shouldBe saved.membersLabel
            legacyEdit.clubLabel shouldBe saved.clubLabel
            legacyEdit.meetup shouldBe saved.meetup
            legacyEdit.images shouldBe saved.images
            legacyEdit.night shouldBe mapOf("action" to "#9b9b9b")
            save(ClubBrand(revision = 2, style = "", membersLabel = "", clubLabel = "", meetup = "",
                images = theme.images.mapValues { "" })).status shouldBe HttpStatusCode.OK
            current() shouldBe ClubBrand(revision = 3)
            preview(proof).body<TInvitationPreview>().brand shouldBe null
            save(ClubBrand(revision = 3, style = "modern", images = mapOf("compactLogo" to image)))
                .status shouldBe HttpStatusCode.OK
            current().style shouldBe null
            val compact = preview(proof).body<TInvitationPreview>()
            compact.logo.isNullOrBlank() shouldBe false
            compact.brand?.images shouldBe emptyMap<String, String>()

            val classic = ClubBrand(
                revision = 4, tagline = "Depuis 1986", accent = "#55e1c3", action = "#ff9456",
                images = mapOf("compactLogo" to "", "logo" to image, "darkLogo" to image)
            )
            save(classic).status shouldBe HttpStatusCode.OK
            val classicPreview = preview(proof).body<TInvitationPreview>()
            classicPreview.brand shouldBe null
            classicPreview.name shouldBe view.name
            classicPreview.logo.isNullOrBlank() shouldBe false

            save(classic.copy(revision = 5, membersLabel = "Les pilotes", images = emptyMap()))
                .status shouldBe HttpStatusCode.OK
            val labeled = requireNotNull(preview(proof).body<TInvitationPreview>().brand)
            labeled.tagline shouldBe classic.tagline
            labeled.night shouldBe current().night

            val effect = ClubBrand(revision = 6, membersLabel = "", effect = "chrome", effectIntensity = 68)
            save(effect.copy(effect = "other")).status shouldBe HttpStatusCode.BadRequest
            save(effect.copy(effectIntensity = 101)).status shouldBe HttpStatusCode.BadRequest
            save(effect).status shouldBe HttpStatusCode.OK
            val branded = requireNotNull(preview(proof).body<TInvitationPreview>().brand)
            branded.effect shouldBe "chrome"
            branded.effectIntensity shouldBe 68
            save(ClubBrand(revision = 7)).status shouldBe HttpStatusCode.OK
            val reloaded = client.get("/api/users/me") { auth(UserStore.user1) }.body<TUser>()
            reloaded.association.brand?.effect shouldBe "chrome"
            reloaded.association.brand?.effectIntensity shouldBe 68
            save(ClubBrand(revision = 8, effect = "none")).status shouldBe HttpStatusCode.OK
            preview(proof).body<TInvitationPreview>().brand shouldBe null
        }
    }
})
