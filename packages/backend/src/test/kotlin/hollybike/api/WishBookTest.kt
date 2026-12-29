package hollybike.api

import hollybike.api.base.*
import hollybike.api.base.IntegrationSpec
import hollybike.api.services.rider.*
import hollybike.api.services.roadbook.LoopRequest
import hollybike.api.services.roadbook.LoopResults
import hollybike.api.stores.UserStore
import io.kotest.matchers.shouldBe
import io.ktor.client.call.*
import io.ktor.client.request.*
import io.ktor.client.statement.*
import io.ktor.http.*

class WishBookTest : IntegrationSpec({
    test("only an ordered snapshot is public, concurrent edits and different owners cannot replace a collection") {
        onPremiseTestApp { client ->
            val owner = UserStore.user1
            val path = "/api/rider/collections"
            suspend fun change(body: CollectionChange, who: Pair<Int, String> = owner) = client.post(path) {
                auth(who)
                contentType(ContentType.Application.Json)
                setBody(body)
            }
            suspend fun shared(token: String) = client.post("/api/collections/shared") {
                contentType(ContentType.Application.Json)
                setBody(SharedKey(token))
            }
            val places = listOf(
                WishPlace("Maison", listOf(5.784, 45.05), "other"),
                WishPlace("Route verte", listOf(5.791, 45.12), "greenway"),
                WishPlace("Col", listOf(5.694, 45.13), "pass"),
            )
            val save = CollectionChange("save", name = "Mon quartier", places = places)
            val created = change(save).body<WishBook>().collections.single()
            val share = CollectionChange("share", created.id, created.revision, selection = listOf(2, 1))
            change(share, UserStore.user2).status shouldBe HttpStatusCode.NotFound
            val snap = change(share).body<WishBook>()
            val key = snap.token!!
            val body = shared(key).bodyAsText()
            listOf("Maison", "5.784", "quartier", "owner").none { it in body } shouldBe true
            shared(key).body<SharedPlaces>().places shouldBe places.drop(1).reversed()
            change(share).status shouldBe HttpStatusCode.Conflict
            val next = change(share.copy(revision = 2, selection = listOf(1))).body<WishBook>().token!!
            shared(key).status shouldBe HttpStatusCode.Gone
            shared(next).body<SharedPlaces>().places shouldBe listOf(places[1])
            change(save.copy(id = created.id, revision = 3)).status shouldBe HttpStatusCode.OK
            shared(next).status shouldBe HttpStatusCode.Gone
            client.get(path) { auth(UserStore.user2) }.body<WishBook>().collections.isEmpty() shouldBe true
            val impossible = client.post("/api/roadbooks/loops") {
                auth(owner)
                contentType(ContentType.Application.Json)
                setBody(LoopRequest(places[0].point, "moto", 100000, deadline = 100000))
            }.body<LoopResults>()
            impossible.choices.isEmpty() shouldBe true
            impossible.issues.isNotEmpty() shouldBe true
        }
    }
})
