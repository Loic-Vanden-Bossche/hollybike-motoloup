package hollybike.api.services.journey

import kotlin.math.*

internal data class Place(val name: String, val anchor: Pixel, val rank: Int)

/** The same signed-distance glyphs as the interactive map, without depending on installed system fonts. */
internal class PreviewFont(bytes: ByteArray) {
	private class Glyph(bytes: ByteArray) {
		var code = 0
		var bitmap = byteArrayOf()
		var width = 0
		var height = 0
		var left = 0
		var top = 0
		var advance = 0

		init {
			bytes.fields { tag ->
				when (tag) {
					8 -> code = readUInt32()
					18 -> bitmap = readByteArray()
					24 -> width = readUInt32() + 6
					32 -> height = readUInt32() + 6
					40 -> left = readSInt32() - 3
					48 -> top = readSInt32() + 27
					56 -> advance = readUInt32()
				}
			}
			require(advance in 0..128 && width in 0..128 && height in 0..128)
			require(bitmap.isEmpty() || bitmap.size == width * height)
		}
	}

	private val glyphs = mutableMapOf<Char, Glyph>()

	init {
		bytes.fields { tag ->
			if (tag == 10) readByteArray().fields { field ->
				if (field == 26) {
					val glyph = Glyph(readByteArray())
					glyphs[glyph.code.toChar()] = glyph
				}
			}
		}
		require("$credit  ·  Mapzen".all { it in glyphs })
	}

	private fun width(text: String) = text.sumOf { glyphs.getValue(it).advance }

	private fun text(canvas: PreviewCanvas, value: String, left: Int, baseline: Int, color: Int, scale: Double = 1.0) {
		for (halo in listOf(true, false)) {
			var offset = 0
			for (c in value) {
				val glyph = glyphs.getValue(c)
				if (glyph.bitmap.isNotEmpty()) {
					val x0 = left + ((offset + glyph.left) * scale).roundToInt()
					val y0 = baseline - (glyph.top * scale).roundToInt()
					for (y in 0 until (glyph.height * scale).roundToInt()) {
						for (x in 0 until (glyph.width * scale).roundToInt()) {
							val u = x / scale
							val v = y / scale
							val dx = u - u.toInt()
							val dy = v - v.toInt()
							val i = v.toInt() * glyph.width + u.toInt()
							fun sample(index: Int) = glyph.bitmap.getOrNull(index)?.toInt()?.and(255) ?: 0
							val a = sample(i) * (1 - dx) + sample(i + 1) * dx
							val b = sample(i + glyph.width) * (1 - dx) + sample(i + glyph.width + 1) * dx
							val distance = a * (1 - dy) + b * dy - 192
							if (halo) canvas.paint(x0+x, y0+y, if (canvas.light) 0xFFFFFF else 0x091C27, (distance + 76) / 42.0)
							else canvas.paint(x0+x, y0+y, color, (distance + 18) / 36.0)
						}
					}
				}
				offset += glyph.advance
			}
		}
	}

	private data class Box(val x: Int, val y: Int, val halfWidth: Int) {
		fun overlaps(other: Box) = abs(x - other.x) < halfWidth + other.halfWidth + 68 && abs(y - other.y) < 94
	}

	fun annotate(canvas: PreviewCanvas, places: List<Place>, relief: Boolean, distances: FloatArray) {
		val occupied = mutableListOf<Box>()
		val seen = mutableSetOf<String>()
		val priority = compareBy<Place> { it.rank }.thenBy {
			hypot(it.anchor.x - WIDTH / 2, it.anchor.y - HEIGHT / 2)
		}
		for ((name, point, rank) in places.sortedWith(priority)) {
			if (name in seen || !name.all { it in glyphs }) continue
			val x = point.x.roundToInt()
			val halfWidth = width(name) / 2
			if (x - halfWidth < 36 || x + halfWidth > WIDTH - 36) continue
			val y = point.y.roundToInt()
			val box = listOf(y, y - 32, y + 32).map { Box(x, it, halfWidth) }.firstOrNull { candidate ->
				candidate.y in 44..HEIGHT - 84 && occupied.none { it.overlaps(candidate) } &&
					!canvas.intersectsRoute(distances, x, candidate.y, halfWidth)
			} ?: continue
			occupied.add(box)
			seen.add(name)
			val ink = if (canvas.light) {
				if (rank == 0) 0x143439 else 0x405C60
			} else {
				if (rank == 0) 0xE2EFED else 0xABC6C8
			}
			text(canvas, name, x - halfWidth, box.y + 8, ink)
			if (occupied.size == 6) break
		}
		val source = if (relief) "$credit  ·  Mapzen" else credit
		text(canvas, source, WIDTH - 36 - (width(source) * .8).roundToInt(), HEIGHT - 24, if (canvas.light) 0x435C60 else 0xB4C9CE, .8)
	}

	private companion object {
		const val credit = "OpenFreeMap  © OpenMapTiles  © OpenStreetMap"
	}
}
