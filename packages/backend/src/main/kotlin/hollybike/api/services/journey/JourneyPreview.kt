package hollybike.api.services.journey

import hollybike.api.types.journey.*
import java.io.ByteArrayOutputStream
import java.io.DataOutputStream
import java.util.zip.CRC32
import java.util.zip.DeflaterOutputStream
import kotlin.math.*

/** A local route thumbnail. No GPS coordinates, tile requests or metadata leave the server. */
internal object JourneyPreview {
	private const val WIDTH = 500
	private const val HEIGHT = 300
	private const val MARGIN = 32
	private const val INK = 0x091923
	private const val TRACE = 0x55E1C3
	private const val FINISH = 0xFF9657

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

	private data class Pixel(val x: Int, val y: Int)

	fun render(track: GeoJson): ByteArray {
		val lines = track.lines().filter { it.size >= 2 }
		require(lines.isNotEmpty()) { "No route to draw" }
		val origin = lines.first().first().first()
		// Unwrap near the start so crossings of the date line stay local.
		fun x(p: GeoJsonCoordinates) = Math.IEEEremainder(p[0] - origin, 360.0)
		fun y(p: GeoJsonCoordinates) = -Math.toDegrees(asinh(tan(Math.toRadians(p[1].coerceIn(-85.05, 85.05)))))
		var west = Double.POSITIVE_INFINITY
		var north = Double.POSITIVE_INFINITY
		var east = Double.NEGATIVE_INFINITY
		var south = Double.NEGATIVE_INFINITY
		for (line in lines) for (point in line) {
			require(point.size >= 2 && point[0] in -180.0..180.0 && point[1] in -90.0..90.0)
			val lon = x(point)
			val lat = y(point)
			west = min(west, lon)
			east = max(east, lon)
			north = min(north, lat)
			south = max(south, lat)
		}
		val scale = min((WIDTH - MARGIN * 2) / (east - west), (HEIGHT - MARGIN * 2) / (south - north))
			.coerceAtMost(1e9)
		fun pixel(p: GeoJsonCoordinates) = Pixel(
			(WIDTH / 2 + (x(p) - (west + east) / 2) * scale).roundToInt(),
			(HEIGHT / 2 + (y(p) - (north + south) / 2) * scale).roundToInt()
		)

		val pixels = background.copyOf()
		// Rasterize each section separately. Never draw a bridge between disconnected tracks.
		val path = BooleanArray(WIDTH * HEIGHT)
		for (line in lines) {
			var a = pixel(line.first())
			for (i in 1 until line.size) {
				val b = pixel(line[i])
				val dx = b.x - a.x
				val dy = b.y - a.y
				val steps = max(1, max(abs(dx), abs(dy)))
				for (j in 0..steps) {
					val px = a.x + (dx * j.toDouble() / steps).roundToInt()
					val py = a.y + (dy * j.toDouble() / steps).roundToInt()
					path[py * WIDTH + px] = true
				}
				a = b
			}
		}
		for ((radius, color) in listOf(4 to INK, 2 to TRACE)) {
			for (i in path.indices) if (path[i]) disc(pixels, Pixel(i % WIDTH, i / WIDTH), radius, color)
		}
		val start = pixel(lines.first().first())
		val end = pixel(lines.last().last())
		disc(pixels, start, 10, INK)
		disc(pixels, start, 8, TRACE)
		disc(pixels, end, 6, INK)
		disc(pixels, end, 4, FINISH)
		return encode(pixels)
	}

	private val background by lazy {
		IntArray(WIDTH * HEIGHT) { i ->
			val x = i % WIDTH
			val y = i / WIDTH
			val shade = (HEIGHT - y) * 10 / HEIGHT
			(if (x % 32 == 26 || y % 32 == 22) 0x172F39 else 0x0B1C26) + shade * 0x010202
		}
	}

	private fun disc(pixels: IntArray, center: Pixel, radius: Int, color: Int) {
		for (y in -radius..radius) for (x in -radius..radius) {
			if (x * x + y * y <= radius * radius) pixels[(center.y + y) * WIDTH + center.x + x] = color
		}
	}

	// RGB PNG, filter 0. Keep native-image independent of AWT, fonts and platform codecs.
	private fun encode(pixels: IntArray): ByteArray {
		val bytes = ByteArrayOutputStream()
		val out = DataOutputStream(bytes)
		fun chunk(name: String, data: ByteArray) {
			val type = name.toByteArray(Charsets.US_ASCII)
			out.writeInt(data.size)
			out.write(type)
			out.write(data)
			val crc = CRC32()
			crc.update(type)
			crc.update(data)
			out.writeInt(crc.value.toInt())
		}
		out.writeLong(0x89504E470D0A1A0AuL.toLong())
		val header = ByteArrayOutputStream()
		DataOutputStream(header).apply {
			writeInt(WIDTH)
			writeInt(HEIGHT)
			write(byteArrayOf(8, 2, 0, 0, 0))
		}
		chunk("IHDR", header.toByteArray())
		val compressed = ByteArrayOutputStream()
		DeflaterOutputStream(compressed).use { stream ->
			val row = ByteArray(1 + WIDTH * 3)
			for (y in 0 until HEIGHT) {
				for (x in 0 until WIDTH) {
					val rgb = pixels[y * WIDTH + x]
					row[1 + x * 3] = (rgb shr 16).toByte()
					row[2 + x * 3] = (rgb shr 8).toByte()
					row[3 + x * 3] = rgb.toByte()
				}
				stream.write(row)
			}
		}
		chunk("IDAT", compressed.toByteArray())
		chunk("IEND", byteArrayOf())
		return bytes.toByteArray()
	}
}
