package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.places.*
import hollybike.api.stores.UserStore
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.client.statement.*
import io.ktor.http.*
import java.util.Base64

class ClubPlacesTest : IntegrationSpec({
    test("club recommendations are collaborative, private, verifiable and moderated") {
        onPremiseTestApp { client ->
            val owner = UserStore.user1
            val rider = UserStore.user2
            val admin = UserStore.admin1
            val other = UserStore.user3
            val path = "/api/places"
            suspend fun change(data: PlaceChange, who: Pair<Int, String> = owner) = client.post(path) {
                auth(who)
                contentType(ContentType.Application.Json)
                setBody(data)
            }
            suspend fun read(suffix: String = "", who: Pair<Int, String> = rider) =
                client.get(path + suffix) { auth(who) }
            val spot = PlaceInput("  Col du Granier  ", "view", listOf(5.914, 45.410), "Vue sur les Bauges")
            for (bad in listOf(spot.copy(point = listOf(88.0, 130.0)), spot.copy(name = " "), spot.copy(category = "x"))) {
                change(PlaceChange("create", place = bad)).status shouldBe HttpStatusCode.BadRequest
            }
            val created = change(PlaceChange("create", place = spot)).body<PlaceDetail>()
            val id = created.item.id
            created.item.name shouldBe "Col du Granier"
            created.item.verified shouldBe null
            created.editable shouldBe true
            read().body<List<ClubPlace>>() shouldBe listOf(created.item)
            read("?after=$id").body<List<ClubPlace>>().isEmpty() shouldBe true
            read("", other).body<List<ClubPlace>>().isEmpty() shouldBe true
            read("/$id", other).status shouldBe HttpStatusCode.NotFound
            val verify = PlaceChange("verify", id, 1)
            change(verify, other).status shouldBe HttpStatusCode.NotFound
            val verified = change(verify, rider).body<PlaceDetail>()
            (verified.item.verified != null) shouldBe true
            (verified.verifier != null) shouldBe true
            verified.editable shouldBe false
            val post = PlaceChange("post", id, 1, comment = "Stationnement à droite")
            change(post.copy(photo = "AA==")).status shouldBe HttpStatusCode.BadRequest
            val picture = requireNotNull(javaClass.classLoader.getResourceAsStream("profile.jpg")).use { it.readBytes() }
            val detail = change(post.copy(photo = Base64.getEncoder().encodeToString(picture)), rider).body<PlaceDetail>()
            val entry = detail.posts.single()
            entry.comment shouldBe post.comment
            entry.photo shouldBe true
            entry.removable shouldBe true
            val photo = "/$id/photos/${entry.id}"
            read(photo, other).status shouldBe HttpStatusCode.NotFound
            read(photo, owner).body<ByteArray>().contentEquals(picture) shouldBe true
            read("/$id", owner).body<PlaceDetail>().posts.single().removable shouldBe false
            val remove = PlaceChange("removePost", id, 1, post = entry.id)
            change(remove, owner).status shouldBe HttpStatusCode.Forbidden
            change(remove, admin).body<PlaceDetail>().posts.isEmpty() shouldBe true
            read(photo).status shouldBe HttpStatusCode.NotFound
            change(post, rider).body<PlaceDetail>().posts.single().photo shouldBe false
            val update = PlaceChange("update", id, 1, spot.copy(category = "picnic"))
            change(update, rider).status shouldBe HttpStatusCode.Forbidden
            change(update).body<PlaceDetail>().item.verified shouldBe null
            change(verify, rider).status shouldBe HttpStatusCode.Conflict
            val delete = PlaceChange("delete", id, 2)
            change(delete, rider).status shouldBe HttpStatusCode.Forbidden
            change(delete).status shouldBe HttpStatusCode.NoContent
            read("/$id").status shouldBe HttpStatusCode.NotFound
        }
    }
})
