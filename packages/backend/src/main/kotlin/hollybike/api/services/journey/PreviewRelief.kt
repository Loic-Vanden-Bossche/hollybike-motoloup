package hollybike.api.services.journey

import ar.com.hjg.pngj.PngReaderByte
import kotlin.math.*

/** Light Mapzen's surface normals from the north-west. Interpolate between samples at output resolution. */
internal class PreviewRelief(png: ByteArray) {
	private val light = FloatArray(256 * 256)

	init {
		val reader = PngReaderByte(png.inputStream())
		try {
			val info = reader.imgInfo
			require(info.cols == 256 && info.rows == 256 && info.bitDepth == 8 && info.channels == 4)
			for (y in 0..255) {
				val row = reader.readRowByte().scanline
				for (x in 0..255) {
					val east = row[x * 4].toInt() and 255
					val north = row[x * 4 + 1].toInt() and 255
					light[y * 256 + x] = ((north - east) / 96f).coerceIn(-1f, 1f)
				}
			}
			reader.end()
		} finally {
			reader.close()
		}
	}

	fun apply(dark: PreviewCanvas, day: PreviewCanvas, origin: Pixel, size: Double) {
		val x0 = origin.x.roundToInt().coerceAtLeast(0)
		val y0 = origin.y.roundToInt().coerceAtLeast(0)
		val x1 = (origin.x + size).roundToInt().coerceAtMost(WIDTH)
		val y1 = (origin.y + size).roundToInt().coerceAtMost(HEIGHT)
		for (y in y0 until y1) {
			val v = ((y + .5 - origin.y) * 256 / size - .5).coerceIn(0.0, 254.999)
			val dy = v - v.toInt()
			for (x in x0 until x1) {
				val u = ((x + .5 - origin.x) * 256 / size - .5).coerceIn(0.0, 254.999)
				val dx = u - u.toInt()
				val i = v.toInt() * 256 + u.toInt()
				val a = light[i] * (1 - dx) + light[i+1] * dx
				val b = light[i+256] * (1 - dx) + light[i+257] * dx
				val slope = a * (1 - dy) + b * dy
				if (slope > 0) {
					dark.paint(x, y, 0x96DFCF, slope * .53)
					day.paint(x, y, 0xFFFDE6, slope * .77)
				} else {
					dark.paint(x, y, 0x030C1D, -slope * .86)
					day.paint(x, y, 0x284F57, -slope * .53)
				}
			}
		}
	}
}
