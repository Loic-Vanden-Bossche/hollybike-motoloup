package hollybike.api

import hollybike.api.base.*
import hollybike.api.services.places.*
import hollybike.api.stores.UserStore
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.client.statement.*
import io.ktor.http.*
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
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

    test("club locations have one main site, an admin-managed private gallery and a separate directory") {
        onPremiseTestApp { client ->
            val admin = UserStore.admin1
            val rider = UserStore.user1
            val other = UserStore.user3
            val path = "/api/places"
            suspend fun change(data: PlaceChange, who: Pair<Int, String> = admin) = client.post(path) {
                auth(who)
                contentType(ContentType.Application.Json)
                setBody(data)
            }
            suspend fun directory(who: Pair<Int, String> = rider) =
                client.get("$path/locations") { auth(who) }.body<ClubLocations>()
            val site = PlaceInput("Local des Bauges", "club", listOf(5.914, 45.410),
                "Entrée côté cour", "Place de la mairie", "Samedi 9 h – 12 h")
            val picture = requireNotNull(javaClass.classLoader.getResourceAsStream("profile.jpg")).use { it.readBytes() }
            val jpeg = Base64.getEncoder().encodeToString(picture)
            val create = PlaceChange("create", place = site, photo = jpeg)
            directory().canManage shouldBe false
            directory(admin).canManage shouldBe true
            change(create, rider).status shouldBe HttpStatusCode.Forbidden
            change(create.copy(photo = "AA==")).status shouldBe HttpStatusCode.BadRequest
            change(create.copy(place = site.copy(hours = "a".repeat(241)))).status shouldBe HttpStatusCode.BadRequest
            directory().locations.isEmpty() shouldBe true
            val first = change(create).body<PlaceDetail>()
            val a = first.item.id
            first.item.primary shouldBe true
            first.item.cover shouldBe first.posts.single().id
            first.item.address shouldBe site.address
            first.item.hours shouldBe site.hours
            val photo = "$path/$a/photos/${first.item.cover}"
            client.get(photo) { auth(rider) }.body<ByteArray>().contentEquals(picture) shouldBe true
            client.get(photo) { auth(other) }.status shouldBe HttpStatusCode.NotFound
            client.get("$path/$a") { auth(rider) }.body<PlaceDetail>().editable shouldBe false
            client.get(path) { auth(rider) }.body<List<ClubPlace>>().isEmpty() shouldBe true
            directory(other).locations.isEmpty() shouldBe true
            val b = change(create.copy(place = site.copy(name = "Atelier"), photo = null)).body<PlaceDetail>().item.id
            directory().locations.map { it.primary } shouldBe listOf(true, false)
            change(PlaceChange("delete", a, 1)).status shouldBe HttpStatusCode.Conflict
            val promote = PlaceChange("primary", b, 1, previousPrimary = a)
            change(promote, rider).status shouldBe HttpStatusCode.Forbidden
            change(promote.copy(previousPrimary = -1)).status shouldBe HttpStatusCode.Conflict
            change(promote).body<PlaceDetail>().item.primary shouldBe true
            directory().locations.map { it.id } shouldBe listOf(b, a)
            change(PlaceChange("delete", a, 1)).status shouldBe HttpStatusCode.Conflict
            val add = PlaceChange("post", a, 2, photo = jpeg, comment = "Parking")
            change(add, rider).status shouldBe HttpStatusCode.Forbidden
            val gallery = change(add).body<PlaceDetail>()
            gallery.posts.size shouldBe 2
            val cover = PlaceChange("cover", a, gallery.revision, post = gallery.posts.first().id)
            change(cover.copy(post = -1)).status shouldBe HttpStatusCode.NotFound
            val selected = change(cover).body<PlaceDetail>()
            directory().locations.last().cover shouldBe cover.post
            val removed = change(cover.copy(action = "removePost", revision = selected.revision)).body<PlaceDetail>()
            removed.item.cover shouldBe first.item.cover
            change(PlaceChange("delete", a, removed.revision)).status shouldBe HttpStatusCode.NoContent
            client.get(photo) { auth(rider) }.status shouldBe HttpStatusCode.NotFound
            val update = PlaceChange("update", b, 2, site.copy(hours = "Dimanche"))
            change(update, rider).status shouldBe HttpStatusCode.Forbidden
            change(update.copy(place = site.copy(category = "road", hours = "", address = ""))).status shouldBe HttpStatusCode.BadRequest
            change(update).body<PlaceDetail>().item.hours shouldBe "Dimanche"
            change(PlaceChange("delete", b, 3)).status shouldBe HttpStatusCode.NoContent
            val ordinary = change(PlaceChange("create", place = site.copy(category = "food", address = "", hours = "")), rider)
                .body<PlaceDetail>()
            change(PlaceChange("update", ordinary.item.id, 1, site), rider).status shouldBe HttpStatusCode.BadRequest
            directory().locations.isEmpty() shouldBe true
        }
    }

    test("simultaneous first locations give the club a single primary") {
        onPremiseTestApp { client ->
            val path = "/api/places"
            val created = coroutineScope {
                listOf("Atelier", "Local").map { name ->
                    async {
                        client.post(path) {
                            auth(UserStore.admin1)
                            contentType(ContentType.Application.Json)
                            setBody(PlaceChange("create", place = PlaceInput(name, "club", listOf(5.9, 45.4))))
                        }.body<PlaceDetail>()
                    }
                }.awaitAll()
            }
            created.count { it.item.primary } shouldBe 1
            val sites = client.get("$path/locations") { auth(UserStore.user2) }.body<ClubLocations>()
            sites.locations.size shouldBe 2
            sites.locations.map { it.primary } shouldBe listOf(true, false)
        }
    }
})
