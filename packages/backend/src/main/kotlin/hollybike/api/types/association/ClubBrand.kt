package hollybike.api.types.association

import hollybike.api.repository.Association
import hollybike.api.signatureService
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlin.math.pow
import kotlin.math.roundToInt

@Serializable
data class ClubBrand(
    val revision: Int = 0,
    val tagline: String = "",
    val about: String = "",
    val website: String = "",
    val email: String = "",
    val accent: String = "",
    val action: String = "",
    val images: Map<String, String> = emptyMap(),
    val day: Map<String, String> = emptyMap(),
    val night: Map<String, String> = emptyMap(),
    // Accepted from older studios and stored brands, cleared by withPalette().
    val style: String? = null,
    // Omitted by older editors. An explicit empty string clears an override.
    val membersLabel: String? = null,
    val clubLabel: String? = null,
    val meetup: String? = null,
    // Missing values come from older editors. "none" and 0 are explicit choices.
    val effect: String? = null,
    val effectIntensity: Int? = null,
)

private val clubEffects = setOf("none", "chrome", "virage", "grenat", "glacier", "dune", "lilas", "foret", "rallye")

internal fun ClubBrand.withEffectSettings(current: ClubBrand): ClubBrand {
    require(effect == null || effect in clubEffects)
    require(effectIntensity == null || effectIntensity in 0..100)
    val selected = effect ?: current.effect
    val intensity = effectIntensity ?: current.effectIntensity ?: selected?.let { 100 }
    return copy(effect = selected, effectIntensity = intensity)
}

@Serializable
data class ClubStudio(val id: Int, val name: String, val editable: Boolean, val brand: ClubBrand)

// Keep the stored JSON readable by 2.9.1 during rollout. The API still sends both settings.
internal fun ClubBrand.storedBranding(): String =
    Json.encodeToString(copy(effect = null, effectIntensity = null))

// 2.9.1 stored the old layout and precomputed button colors together.
// Normalize those rows on read without rewriting the club or bumping its revision.
internal fun decodeClubBrand(branding: String, effect: String? = null, intensity: Int? = null): ClubBrand {
    val stored = Json.decodeFromString<ClubBrand>(branding)
    val brand = stored.copy(effect = effect ?: stored.effect, effectIntensity = intensity ?: stored.effectIntensity)
    return if (brand.style != null || "onAction" in brand.day || "onAction" in brand.night) {
        brand.withPalette()
    } else brand
}

internal fun Association.brandFiles(): ClubBrand {
    val data = decodeClubBrand(branding, brandEffect, brandEffectIntensity)
    return data.copy(images = data.images + listOfNotNull(picture?.let { "logo" to it }))
}

internal fun Association.signedBrand(): ClubBrand? {
    if (branding == "{}" && brandEffect == null && brandEffectIntensity == null) return null
    val data = decodeClubBrand(branding, brandEffect, brandEffectIntensity)
    return data.copy(images = data.images.mapValues { signatureService.sign(it.value) })
}

// Keep text legible against both the base surface and the raised card in each theme.
internal fun ClubBrand.withPalette(): ClubBrand {
    val seeds = mapOf("accent" to accent, "action" to action).filterValues { it.isNotEmpty() }
    return copy(
        style = null,
        day = seeds.mapValues { tint(it.value, false) },
        night = seeds.mapValues { tint(it.value, true) }
    )
}

private fun tint(seed: String, night: Boolean): String {
    val rgb = seed.drop(1).chunked(2).map { it.toInt(16) }
    for (step in 0..100) {
        val channels = rgb.map { (it + ((if (night) 255 else 0) - it) * step / 100.0).roundToInt() }
        val linear = channels.map {
            val n = it / 255.0
            if (n <= .04045) n / 12.92 else ((n + .055) / 1.055).pow(2.4)
        }
        val l = linear[0] * .2126 + linear[1] * .7152 + linear[2] * .0722
        if (if (night) l >= .32 else l <= .14) {
            return channels.joinToString("", prefix = "#") { it.toString(16).padStart(2, '0') }
        }
    }
    error("Unreachable tint")
}
