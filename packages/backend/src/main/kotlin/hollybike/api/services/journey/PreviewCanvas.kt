package hollybike.api.services.journey

import kotlin.math.*

/** Small RGB rasterizer for the headless native server. All coordinates are in output pixels. */
internal class PreviewCanvas(val light: Boolean) {
	val pixels = IntArray(WIDTH * HEIGHT) { if (light) 0xE2EDE4 else 0x142C3B }
	private val trace = if (light) 0x00695F else 0x55E1C3
	private val arrival = if (light) 0xB04416 else 0xFF9657

	fun paint(x: Int, y: Int, color: Int, opacity: Double) {
		if (x !in 0 until WIDTH || y !in 0 until HEIGHT || opacity <= 0) return
		val i = y * WIDTH + x
		pixels[i] = if (opacity >= 1) color else blend(pixels[i], color, opacity)
	}

	private fun blend(a: Int, b: Int, opacity: Double): Int {
		val k = (opacity * 256).roundToInt()
		val rb = ((a and 0xff00ff) * (256 - k) + (b and 0xff00ff) * k) ushr 8
		val g = ((a and 0xff00) * (256 - k) + (b and 0xff00) * k) ushr 8
		return (rb and 0xff00ff) or (g and 0xff00)
	}

	/** Scanline even/odd fill. Rings in one feature share the scan, preserving islands and lakes. */
	fun fill(rings: List<List<Pixel>>, color: Int) {
		val crossings = arrayOfNulls<MutableList<Double>>(HEIGHT)
		var first = HEIGHT
		var last = -1
		for (ring in rings) {
			var a = ring.last()
			for (b in ring) {
				val start = min(a.y, b.y).roundToInt().coerceAtLeast(0)
				val end = max(a.y, b.y).roundToInt().coerceAtMost(HEIGHT)
				if (start < end) {
					first = min(first, start)
					last = max(last, end - 1)
					val dx = (b.x - a.x) / (b.y - a.y)
					for (y in start until end) {
						val row = crossings[y] ?: ArrayList<Double>().also { crossings[y] = it }
						row.add(a.x + (y + 0.5 - a.y) * dx)
					}
				}
				a = b
			}
		}
		for (y in first..last) {
			val row = crossings[y] ?: continue
			row.sort()
			for (i in 1 until row.size step 2) {
				val left = row[i-1].roundToInt().coerceIn(0, WIDTH)
				val right = row[i].roundToInt().coerceIn(0, WIDTH)
				pixels.fill(color, y * WIDTH + left, y * WIDTH + right)
			}
		}
	}

	// Visit only a narrow band along each segment, including round caps at both ends.
	private inline fun stroke(points: List<Pixel>, radius: Double, visit: (Int, Int, Double) -> Unit) {
		var a = points.first()
		for (i in 1 until points.size) {
			val b = points[i]
			val dx = b.x - a.x
			val dy = b.y - a.y
			val length2 = dx * dx + dy * dy
			val y0 = floor(min(a.y, b.y) - radius).toInt().coerceAtLeast(0)
			val y1 = ceil(max(a.y, b.y) + radius).toInt().coerceAtMost(HEIGHT - 1)
			for (y in y0..y1) {
				val offset = y + 0.5 - a.y
				val x0 = if (dy == 0.0) a.x else a.x + dx * ((offset - radius) / dy).coerceIn(0.0, 1.0)
				val x1 = if (dy == 0.0) b.x else a.x + dx * ((offset + radius) / dy).coerceIn(0.0, 1.0)
				val start = floor(min(x0, x1) - radius).toInt().coerceAtLeast(0)
				val end = ceil(max(x0, x1) + radius).toInt().coerceAtMost(WIDTH - 1)
				for (x in start..end) {
					val px = x + 0.5 - a.x
					val t = if (length2 == 0.0) 0.0 else ((px * dx + offset * dy) / length2).coerceIn(0.0, 1.0)
					val u = px - t * dx
					val v = offset - t * dy
					val d2 = u * u + v * v
					if (d2 <= radius * radius) visit(x, y, sqrt(d2))
				}
			}
			a = b
		}
	}

	fun road(points: List<Pixel>, width: Double, color: Int) {
		val radius = width * .5 + .5
		stroke(points, radius) { x, y, d -> paint(x, y, color, radius - d) }
	}

	fun shade() {
		for (y in 0 until HEIGHT) for (x in 0 until WIDTH) {
			val u = (x - WIDTH * .48) / (WIDTH * .55)
			val v = (y - HEIGHT * .41) / (HEIGHT * .66)
			val i = y * WIDTH + x
			val footer = ((y - HEIGHT + 72) / 72.0).coerceAtLeast(0.0)
			val shade = ((u*u + v*v) * (if (light) .16 else .36) + footer * .55).coerceAtMost(.90)
			// Limit near-identical background shades for compact PNGs. Keep the route and type full colour.
			pixels[i] = blend(pixels[i], if (light) 0xF8FCFA else 0x03121E, shade) and 0xFCFCFC
		}
	}

	fun routeMask(lines: List<List<Pixel>>): FloatArray {
		val distances = FloatArray(pixels.size) { 64f }
		// Union the sections before shading. Tight hairpins and repeated GPS fixes never build up opacity.
		for (line in lines) stroke(line, 2.0) { x, y, d ->
			val i = y * WIDTH + x
			distances[i] = min(distances[i], d.toFloat())
		}
		// Two chamfer passes extend the glow in constant time regardless of track length.
		for (step in listOf(1, -1)) {
			val range = WIDTH + 1 until distances.size - WIDTH - 1
			for (i in if (step == 1) range else range.reversed()) {
				val row = i - step * WIDTH
				distances[i] = min(min(distances[i], distances[i - step] + 1),
					min(distances[row] + 1, min(distances[row-1], distances[row+1]) + 1.4142f))
			}
		}
		return distances
	}

	fun drawRoute(lines: List<List<Pixel>>, distances: FloatArray) {
		val glow = if (light) 0x006961 else 0x27FFD5
		val outline = if (light) 0xFAFFFE else 0x06252B
		for (i in distances.indices) {
			val d = distances[i].toDouble()
			if (d > 40) continue
			var color = blend(pixels[i], glow, (1 - d / 40).pow(2) * .42)
			color = blend(color, outline, (8 - d).coerceIn(0.0, 1.0))
			color = blend(color, trace, (5.2 - d).coerceIn(0.0, 1.0))
			pixels[i] = color
		}
		val start = lines.first().first()
		val finish = lines.last().last()
		val loop = hypot(start.x - finish.x, start.y - finish.y) < 49
		if (!loop) marker(start, trace, false)
		marker(finish, arrival, loop)
	}

	// Check the whole line under a place label, including long segments with sparse GPS samples.
	fun intersectsRoute(distances: FloatArray, x: Int, y: Int, halfWidth: Int): Boolean {
		for (row in y - 16..y + 16 step 4) {
			for (col in x - halfWidth..x + halfWidth step 4) {
				if (distances[row * WIDTH + col] < 34) return true
			}
		}
		return false
	}

	private fun marker(center: Pixel, color: Int, loop: Boolean) {
		val cx = center.x.roundToInt()
		val cy = center.y.roundToInt()
		for (y in -55..55) for (x in -55..55) {
			val d = sqrt((x*x + y*y).toDouble())
			fun layer(radius: Double, rgb: Int) = paint(cx+x, cy+y, rgb, radius + .5 - d)
			paint(cx+x, cy+y, color, (1 - d / 55).coerceAtLeast(0.0) * .46)
			layer(25.0, if (light) 0xFFFFFF else 0x071D25)
			layer(20.0, if (loop) trace else if (light) 0x173B41 else 0xF5FFFE)
			layer(16.0, if (light) 0xFFFFFF else 0x0C2732)
			layer(if (color == arrival) 14.5 else 11.0, color)
			// A checkered flag also distinguishes arrival without relying on colour.
			if (color == arrival && ((x in -8..-6 && y in -8..9) ||
				(x in -5..9 && y in -8..3 && ((x + 5) / 5 + (y + 8) / 4) % 2 == 0))) {
				paint(cx+x, cy+y, if (light) 0xFFFFFF else 0x102630, 1.0)
			}
		}
	}
}
