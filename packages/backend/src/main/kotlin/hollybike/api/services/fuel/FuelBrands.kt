package hollybike.api.services.fuel

/**
 * Chiffrex / OpenStreetMap (ODbL). Keep this directory separate from the
 * DGCCRF prices. Only official station ids are shared between the two feeds.
 */
internal class FuelBrands {
    private data class Snapshot(val importedAt: Long, val names: Map<Long, String>)

    @Volatile
    private var current: Snapshot? = null

    fun publish(csv: String, importedAt: Long) {
        val names = readFuelBrands(csv)
        val previous = current
        // Never replace a complete directory with a partial download.
        require(names.size >= 5000 && names.size >= (previous?.names?.size ?: 0) * 0.85)
        current = Snapshot(importedAt, names)
    }

    fun enrich(catalog: FuelCatalog): FuelCatalog {
        val snapshot = current ?: return catalog
        return catalog.copy(
            brandsImportedAt = snapshot.importedAt,
            stations = catalog.stations.map { station ->
                val name = snapshot.names[station.id]
                if (name == null) station else station.copy(brand = name)
            },
        )
    }
}

// Read only the leading id and name columns, never the address or coordinates.
// These columns are single-line fields. Discard non-display tags and
// generic placeholders instead of treating them as a network.
private val record = Regex("""^(\d{1,15}),(?:"([^"]{1,64})"|([^",]{1,64})),""")
private val label = Regex("""[\p{L}\p{M}0-9 .&'’()/!,–-]+""")
private val placeholders = setOf("ABANDONNED", "INDEPENDANTE", "INDÉPENDANTE", "STATION SERVICE", "STATION-SERVICE")

internal fun readFuelBrands(csv: String): Map<Long, String> {
    val lines = csv.lineSequence().iterator()
    require(lines.next().removePrefix("\uFEFF").startsWith("id_station_officiel,nom_normalise,"))
    val names = mutableMapOf<Long, String>()
    for (line in lines) {
        val match = record.find(line) ?: continue
        val id = match.groupValues[1].toLongOrNull() ?: continue
        val name = (match.groups[2] ?: match.groups[3])!!.value.trim()
        if (id <= 0 || !label.matches(name) || !name.any(Char::isLetter) ||
            name.startsWith("DELETE TAG", ignoreCase = true) ||
            name.uppercase() in placeholders
        ) continue
        require(names.put(id, name) == null)
    }
    return names
}
