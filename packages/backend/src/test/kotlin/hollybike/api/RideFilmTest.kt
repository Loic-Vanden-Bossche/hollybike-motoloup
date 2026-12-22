package hollybike.api

import hollybike.api.services.film.*
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.kotest.matchers.shouldNotBe
import kotlinx.serialization.json.Json

class RideFilmTest : FunSpec({
    val raw = FilmReel("Col", 100, "cover", 2, listOf("Léa", "Sam"), listOf(null, "portrait"),
        listOf("plan"), listOf("Col du Granier"), listOf(FilmPhoto("photo", null, null, 0)),
        listOf("trace"), listOf(1))

    test("sign every asset without making revisions depend on expiring URLs") {
        val first = raw.signed { "first/$it" }
        first.cover shouldBe "first/cover"
        first.avatars shouldBe listOf(null, "first/portrait")
        first.routes.single() shouldBe "first/plan"
        first.tracks.single() shouldBe "first/trace"
        first.photos.single().url shouldBe "first/photo"
        first.revision shouldBe raw.signed { "next/$it" }.revision
    }

    test("the export revision detects a membership, author, stage or media change") {
        val initial = raw.signed { it }.revision
        listOf(raw.copy(credits = emptyList()), raw.copy(photos = emptyList()),
            raw.copy(avatars = listOf(null, null)), raw.copy(cover = null), raw.copy(trackOwners = listOf(0)),
            raw.copy(tracks = emptyList()), raw.copy(stages = listOf("Autre")), raw.copy(tracks = listOf("other")),
            raw.copy(photos = listOf(FilmPhoto("photo", 1.0, 2.0, 0)))).forEach {
            it.signed { path -> path }.revision shouldNotBe initial
        }
    }

    test("the whole roster appears including riders without a recording") {
        val reel = Json.decodeFromString<FilmReel>(Json.encodeToString(raw))
        reel.credits.size shouldBe reel.participants
        reel.credits[reel.photos.single().owner] shouldBe "Léa"
        reel.credits[reel.trackOwners.single()] shouldBe "Sam"
    }
})
