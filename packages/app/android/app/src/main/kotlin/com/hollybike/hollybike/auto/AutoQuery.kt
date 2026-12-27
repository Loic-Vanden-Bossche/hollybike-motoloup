package com.hollybike.hollybike.auto

import java.net.URLDecoder

internal data class AutoPlace(val label: String, val point: AutoPoint)

internal data class AutoQuery(val text: String, val point: AutoPoint?) {
    companion object {
        private val coordinates = Regex("""^([+-]?\d{1,3}(?:\.\d+)?),\s*([+-]?\d{1,3}(?:\.\d+)?)(?:\s*\((.{1,90})\))?$""")

        fun search(value: String): AutoQuery? {
            val text = value.trim()
            if (text.isEmpty() || text.length > 150 || text.any { it.isISOControl() || it == '\uFFFD' }) return null
            val match = coordinates.matchEntire(text) ?: return AutoQuery(text, null)
            val (lat, lon, name) = match.destructured
            val point = AutoPoint.read(lat.toDoubleOrNull(), lon.toDoubleOrNull()) ?: return null
            return AutoQuery(name.ifBlank { "$lat, $lon" }, point)
        }

        /** In geo:lat,lon?q=… the coordinates can be a search bias, not the destination. */
        fun parse(raw: String?): AutoQuery? {
            if (raw == null || !raw.startsWith("geo:") || raw.length > 2048 || '#' in raw) return null
            val base = raw.substringAfter("geo:").substringBefore('?')
            val origin = search(base)?.takeIf { it.point != null } ?: return null
            val params = raw.substringAfter('?', "").split('&')
            val queries = params.filter { it.startsWith("q=") }
            if (queries.size > 1 || "intent=add_a_stop" in params) return null
            if (queries.isEmpty()) return origin.takeUnless { it.point == AutoPoint(0.0, 0.0) }
            return try {
                search(URLDecoder.decode(queries.single().drop(2), "UTF-8"))
            } catch (_: IllegalArgumentException) { null }
        }
    }
}
