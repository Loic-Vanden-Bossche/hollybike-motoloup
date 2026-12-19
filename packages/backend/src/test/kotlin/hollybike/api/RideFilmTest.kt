package hollybike.api

import hollybike.api.services.film.*
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.kotest.matchers.shouldNotBe
import kotlinx.serialization.SerializationException
import io.kotest.assertions.throwables.shouldThrow
import kotlinx.serialization.json.Json

class RideFilmTest : FunSpec({
    val consent = FilmConsent(false, false, false)
    val raw = FilmReel("Col", 100, 4, listOf("plan"), listOf(FilmPhoto("photo", null, null)),
        listOf("trace"), listOf("Léa"), consent, true)

    test("sign every asset without making revisions depend on expiring URLs") {
        val first = raw.signed { "first/$it" }
        first.routes.single() shouldBe "first/plan"
        first.tracks.single() shouldBe "first/trace"
        first.photos.single().url shouldBe "first/photo"
        first.revision shouldBe raw.signed { "next/$it" }.revision
    }

    test("the export revision detects a withdrawal, a replaced asset and location edits") {
        val initial = raw.signed { it }.revision
        listOf(raw.copy(credits = emptyList()), raw.copy(photos = emptyList()),
            raw.copy(tracks = emptyList()), raw.copy(tracks = listOf("other")),
            raw.copy(photos = listOf(FilmPhoto("photo", 1.0, 2.0)))).forEach {
            it.signed { path -> path }.revision shouldNotBe initial
        }
    }

    test("consent requires all three explicit choices") {
        shouldThrow<SerializationException> { Json.decodeFromString<FilmConsent>("""{"photos":true}""") }
    }
})
