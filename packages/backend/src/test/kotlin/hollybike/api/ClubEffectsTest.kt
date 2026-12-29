package hollybike.api

import hollybike.api.types.association.ClubBrand
import hollybike.api.types.association.decodeClubBrand
import hollybike.api.types.association.storedBranding
import hollybike.api.types.association.withEffectSettings
import hollybike.api.types.association.withPalette
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import kotlinx.serialization.json.Json

class ClubEffectsTest : FunSpec({
    test("club branding stays readable by 2.9.1 while effects round-trip in their own columns") {
        val original = ClubBrand(revision = 8, tagline = "Les cols", images = mapOf("cover" to "col.jpg"))
        for ((effect, intensity) in listOf("chrome" to 100, "none" to 0, "foret" to 32)) {
            val edited = original.copy(effect = effect, effectIntensity = intensity)
            edited.storedBranding() shouldBe Json.encodeToString(original)
            decodeClubBrand(edited.storedBranding(), effect, intensity) shouldBe edited
        }
        decodeClubBrand("{}", "chrome", 100) shouldBe ClubBrand(effect = "chrome", effectIntensity = 100)
    }

    test("club effects are opt-in and independent of palette settings") {
        val original = ClubBrand()
        Json.encodeToString(original.withEffectSettings(original)) shouldBe "{}"
        for (effect in listOf("chrome", "virage", "grenat", "glacier", "dune", "lilas", "foret", "rallye")) {
            val saved = ClubBrand(effect = effect).withEffectSettings(original).withPalette()
            saved shouldBe ClubBrand(effect = effect, effectIntensity = 100)
            decodeClubBrand(Json.encodeToString(saved)) shouldBe saved
        }
    }

    test("an old editor preserves the settings and an administrator can disable or adjust them") {
        val current = ClubBrand(effect = "glacier", effectIntensity = 63)
        ClubBrand().withEffectSettings(current) shouldBe current
        ClubBrand(effect = "none").withEffectSettings(current) shouldBe current.copy(effect = "none")
        ClubBrand(effectIntensity = 0).withEffectSettings(current) shouldBe current.copy(effectIntensity = 0)
        for (bad in listOf(ClubBrand(effect = ""), ClubBrand(effect = "unknown"),
            ClubBrand(effectIntensity = -1), ClubBrand(effectIntensity = 101))) {
            shouldThrow<IllegalArgumentException> { bad.withEffectSettings(current) }
        }
    }

    test("the Moto-Loup migration uses the same palette as a fresh save") {
        val brand = ClubBrand(accent = "#445467", action = "#535f70", effect = "chrome").withPalette()
        brand.day shouldBe mapOf("accent" to "#445467", "action" to "#535f70")
        brand.night shouldBe mapOf("accent" to "#939ca7", "action" to "#939aa5")
    }
})
