package hollybike.api.types.journey

import java.util.UUID

/** A single database key publishes both variants. Older single-image keys remain valid. */
internal object JourneyPreviewKeys {
	const val MAP_PREFIX = "map-v3-"
	private const val ROUTE_PREFIX = "route-v3-"

	fun create(id: Int, mapped: Boolean): String =
		"j/$id/${if (mapped) MAP_PREFIX else ROUTE_PREFIX}${UUID.randomUUID()}"

	fun light(id: Int, key: String?): String? {
		if (key == null) return null
		return if (key.startsWith("j/$id/$MAP_PREFIX") || key.startsWith("j/$id/$ROUTE_PREFIX")) {
			"$key-light"
		} else null
	}

	fun all(id: Int, key: String?) = listOfNotNull(key, light(id, key))
}
