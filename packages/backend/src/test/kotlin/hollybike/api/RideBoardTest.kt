package hollybike.api

import hollybike.api.services.group.*
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe

class RideBoardTest : FunSpec({
    val post = BoardChange("post", text = "  Col\nà 10 h  ", options = listOf(" Café ", "Déjeuner"))
    test("members can discuss and poll, organizers alone can send instructions") {
        post.body() shouldBe "Col\nà 10 h"
        post.optionsForPost(false) shouldBe listOf("Café", "Déjeuner")
        for (special in listOf(
            post.copy(announcement = true), post.copy(announcement = true, required = true),
            post.copy(pinned = true), post.copy(pace = "main"),
        )) {
            shouldThrow<GroupDenied> { special.optionsForPost(false) }
            special.optionsForPost(true) shouldBe post.optionsForPost(true)
        }
        shouldThrow<IllegalArgumentException> { post.copy(required = true).optionsForPost(true) }
        shouldThrow<IllegalArgumentException> { post.copy(pace = "invalid").optionsForPost(true) }
    }
    test("blank, duplicate and oversized content is rejected before storage") {
        for (text in listOf(null, "\n  ", "a\u0000b", "a".repeat(1001))) {
            shouldThrow<IllegalArgumentException> { post.copy(text = text).body() }
        }
        for (options in listOf(
            listOf("a"), List(6) { it.toString() }, listOf(" Café", "CAFÉ "), listOf(" ", "b"),
            listOf("a", "b".repeat(81)), listOf("a", "b\nc"),
        )) shouldThrow<IllegalArgumentException> { post.copy(options = options).optionsForPost(true) }
    }
})
