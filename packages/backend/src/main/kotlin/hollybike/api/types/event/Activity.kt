package hollybike.api.types.event

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

internal val activities = setOf("moto", "road", "leisure", "hybrid", "gravel", "mtb")
internal val levels = setOf("easy", "moderate", "hard")

@Serializable
data class Difficulty(
    val effort: String? = null,
    val technical: String? = null,
    val climbMeters: Int? = null,
    val waterGapMeters: Int? = null,
    val seconds: Int? = null,
    val note: String? = null,
) {
    fun valid() = (effort == null || effort in levels) && (technical == null || technical in levels) &&
        listOfNotNull(climbMeters, waterGapMeters).all { it in 0..1_000_000 } &&
        (seconds == null || seconds in 0..604800) &&
        (note == null || note.length <= 300 && '\u0000' !in note)

    fun encoded() = if (this == Difficulty()) null else Json.encodeToString(this)
}
