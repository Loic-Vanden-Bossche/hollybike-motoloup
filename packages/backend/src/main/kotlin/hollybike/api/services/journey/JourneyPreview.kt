package hollybike.api.services.journey

import hollybike.api.types.journey.*
import java.io.ByteArrayOutputStream
import ar.com.hjg.pngj.FilterType
import ar.com.hjg.pngj.ImageInfo
import ar.com.hjg.pngj.ImageLineByte
import ar.com.hjg.pngj.PngWriter
import kotlin.math.*

internal const val WIDTH = 1000
internal const val HEIGHT = 600
internal data class PreviewImages(val dark: ByteArray, val light: ByteArray)
internal data class Pixel(val x: Double, val y: Double)
internal data class Tile(val z: Int, val x: Int, val y: Int)

/** The route and the vector tiles share one unrounded Web Mercator transform. */
internal class JourneyPreview(track: GeoJson) {
	private val lines: List<List<Pixel>>
	private val scale: Double
	private val left: Double
	private val top: Double

	private fun GeoJson.lines(): List<List<GeoJsonCoordinates>> = when (this) {
		is FeatureCollection -> features.flatMap { it.lines() }
		is GeometryCollection -> geometries.flatMap { it.lines() }
		is Feature -> geometry?.lines().orEmpty()
		is LineString -> listOf(coordinates)
		is MultiLineString -> coordinates
		is Polygon -> coordinates
		is MultiPolygon -> coordinates.flatten()
		is Point, is MultiPoint -> emptyList()
	}

	init {
		val sections = track.lines().filter { it.size >= 2 }
		require(sections.isNotEmpty()) { "No route to draw" }
		val origin = requireNotNull(sections.first().first().firstOrNull()) { "Missing longitude" }
		// Unwrap around the departure, including for tiles straddling the date line.
		fun x(p: GeoJsonCoordinates) = 0.5 + (origin + Math.IEEEremainder(p[0] - origin, 360.0)) / 360
		fun y(p: GeoJsonCoordinates) = 0.5 - asinh(tan(Math.toRadians(p[1].coerceIn(-85.05, 85.05)))) / (2 * PI)
		var west = Double.POSITIVE_INFINITY
		var north = Double.POSITIVE_INFINITY
		var east = Double.NEGATIVE_INFINITY
		var south = Double.NEGATIVE_INFINITY
		for (line in sections) for (point in line) {
			require(point.size >= 2 && point[0] in -180.0..180.0 && point[1] in -90.0..90.0)
			val lon = x(point)
			val lat = y(point)
			west = min(west, lon)
			east = max(east, lon)
			north = min(north, lat)
			south = max(south, lat)
		}
		// Keep breathing room for markers and attribution, even on a vertical ride.
		scale = minOf((WIDTH - 176) / (east - west), (HEIGHT - 156) / (south - north), 1024.0 * (1 shl 14))
		left = (west + east) / 2 - WIDTH / (2 * scale)
		top = (north + south) / 2 - (HEIGHT / 2 - 8) / scale
		lines = sections.map { line ->
			line.map { Pixel((x(it) - left) * scale, (y(it) - top) * scale) }
		}
	}

	// At most 3 x 2 tiles. Wrap only the request, never the projected coordinates.
	private val zoom = floor(log2(scale / HEIGHT)).toInt().coerceIn(0, 14)
	private val count = 1 shl zoom
	val tiles = buildMap {
		for (x in floor(left * count).toInt()..floor((left + WIDTH / scale) * count).toInt()) {
			for (y in floor(top * count).toInt()..floor((top + HEIGHT / scale) * count).toInt()) {
				if (y in 0 until count) {
					put(Pixel((x.toDouble() / count - left) * scale, (y.toDouble() / count - top) * scale),
						Tile(zoom, x.mod(count), y))
				}
			}
		}
	}

	// One tile set, vector projection and route mask for both palettes.
	fun render(map: MapData? = null): PreviewImages {
		val dark = PreviewCanvas(light = false)
		val light = PreviewCanvas(light = true)
		val scene = VectorMap()
		if (map != null) {
			for ((corner, tile) in tiles) scene.add(map.tiles.getValue(tile), corner, scale / count)
			scene.draw(dark, light)
			for ((corner, tile) in tiles) map.relief[tile]?.apply(dark, light, corner, scale / count)
		}
		val distances = dark.routeMask(lines)
		fun finish(canvas: PreviewCanvas): ByteArray {
			canvas.shade()
			canvas.drawRoute(lines, distances)
			map?.font?.annotate(canvas, scene.labels, map.relief.isNotEmpty(), distances)
			return encode(canvas.pixels)
		}
		return PreviewImages(finish(dark), finish(light))
	}

	// Use raw RGB rows. No AWT, native image codecs or installed fonts.
	private fun encode(pixels: IntArray): ByteArray {
		val bytes = ByteArrayOutputStream()
		val info = ImageInfo(WIDTH, HEIGHT, 8, false)
		val writer = PngWriter(bytes, info)
		try {
			writer.setFilterType(FilterType.FILTER_NONE)
			val row = ImageLineByte(info)
			for (y in 0 until HEIGHT) {
				for (x in 0 until WIDTH) {
					val rgb = pixels[y * WIDTH + x]
					row.scanline[x * 3] = (rgb shr 16).toByte()
					row.scanline[x * 3 + 1] = (rgb shr 8).toByte()
					row.scanline[x * 3 + 2] = rgb.toByte()
				}
				writer.writeRow(row)
			}
			writer.end()
		} finally {
			writer.close()
		}
		return bytes.toByteArray()
	}
}
