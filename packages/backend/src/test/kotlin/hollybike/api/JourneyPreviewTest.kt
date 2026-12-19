package hollybike.api

import com.google.protobuf.CodedOutputStream
import hollybike.api.services.journey.JourneyPreview
import hollybike.api.services.journey.PreviewMapSource
import hollybike.api.services.journey.Tile
import java.io.ByteArrayOutputStream
import hollybike.api.types.journey.*
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import javax.imageio.ImageIO

class JourneyPreviewTest : FunSpec({
	fun line(vararg xs: Double) = xs.map { listOf(it, 45.0, 321.0) }
	fun preview(track: GeoJson) = ImageIO.read(JourneyPreview(track).render().dark.inputStream())
	val mint = 0x55E1C3
	val orange = 0xFF9657

	test("The static preview is a 1000 by 600 PNG with a correctly framed long track") {
		val track = LineString(List(10001) { listOf(it / 10000.0, 45.0) })
		val image = preview(FeatureCollection(listOf(Feature(properties = null, geometry = track))))
		image.width shouldBe 1000
		image.height shouldBe 600
		image.getRGB(88, 292) and 0xffffff shouldBe mint
		image.getRGB(500, 292) and 0xffffff shouldBe mint
		image.getRGB(912, 292) and 0xffffff shouldBe orange
	}
	test("Disconnected lines do not get connected and waypoints do not change bounds") {
		val track = MultiLineString(listOf(line(0.0, 1.0), line(3.0, 4.0)))
		val image = preview(GeometryCollection(listOf(Point(listOf(120.0, 0.0)), track)))
		image.getRGB(180, 292) and 0xffffff shouldBe mint
		image.getRGB(820, 292) and 0xffffff shouldBe mint
		image.getRGB(500, 292) shouldBe image.getRGB(501, 292)
		(image.getRGB(500, 292) and 0xffffff == mint) shouldBe false
	}
	test("Repeated points, northbound and date-line tracks render correctly") {
		preview(LineString(line(1.0, 1.0))).getRGB(500, 292) and 0xffffff shouldBe orange
		preview(LineString(listOf(listOf(2.0, 45.0), listOf(2.0, 46.0)))).getRGB(500, 70) and 0xffffff shouldBe orange
		preview(LineString(line(179.0, -179.0))).getRGB(912, 292) and 0xffffff shouldBe orange
	}
	test("Empty and invalid tracks cannot create a misleading thumbnail") {
		shouldThrow<IllegalArgumentException> { JourneyPreview(LineString(emptyList())) }
		shouldThrow<IllegalArgumentException> { JourneyPreview(LineString(line(1.0, Double.NaN))) }
	}
	test("Tile requests straddling the date line wrap locally and stay bounded") {
		val tiles = JourneyPreview(LineString(line(179.99, -179.99))).tiles.values
		(tiles.size in 2..6) shouldBe true
		tiles.map { it.x }.toSet() shouldBe setOf(0, (1 shl tiles.first().z) - 1)
		tiles.all { it.y in 0 until (1 shl it.z) } shouldBe true
	}

	test("Basemap requests use only tile indices and are reused") {
		val requests = java.util.concurrent.ConcurrentLinkedQueue<String>()
		val normal = ByteArrayOutputStream().apply {
			ImageIO.write(java.awt.image.BufferedImage(256, 256, java.awt.image.BufferedImage.TYPE_INT_ARGB), "png", this)
		}.toByteArray()
		val host = "https://tiles.openfreemap.org"
		val source = PreviewMapSource { url ->
			requests.add(url)
			when (url) {
				"$host/planet" -> """{"tiles":["$host/planet/demo/{z}/{x}/{y}.pbf"]}""".toByteArray()
				"$host/fonts/Noto%20Sans%20Bold/0-255.pbf" -> testFont()
				else -> if (url.endsWith(".png")) normal else waterTile()
			}
		}
		val preview = JourneyPreview(LineString(line(2.14, 2.26)))
		val tiles = preview.tiles.values
		val map = source.load(tiles)
		source.load(tiles)
		map.relief.size shouldBe tiles.distinct().size
		requests.size shouldBe 2 * tiles.distinct().size + 2
		for (tile in tiles) requests.contains("$host/planet/demo/${tile.z}/${tile.x}/${tile.y}.pbf") shouldBe true
		val pair = preview.render(map)
		val image = ImageIO.read(pair.dark.inputStream())
		val day = ImageIO.read(pair.light.inputStream())
		day.width shouldBe image.width
		day.height shouldBe image.height
		day.getRGB(500, 292) and 0xffffff shouldBe 0x00695F
		day.getRGB(88, 292) and 0xffffff shouldBe 0x00695F
		day.getRGB(912, 292) and 0xffffff shouldBe 0xB04416
		(day.getRGB(500, 210) and 255 > 180) shouldBe true
		// The full-tile water polygon affects the background even across tile edges, never the trace.
		for (x in 0 until image.width) {
			val color = image.getRGB(x, 210)
			((color and 255) > ((color shr 8) and 255) + 10) shouldBe true
		}
		image.getRGB(500, 292) and 0xffffff shouldBe mint
	}

	test("Unavailable relief still renders a complete vector map") {
		val source = PreviewMapSource { url ->
			when {
				url.endsWith("/planet") -> """{"tiles":["https://tiles.openfreemap.org/planet/demo/{z}/{x}/{y}.pbf"]}""".toByteArray()
				url.endsWith("0-255.pbf") -> testFont()
				url.endsWith(".png") -> throw java.io.IOException()
				else -> waterTile()
			}
		}
		val preview = JourneyPreview(LineString(line(2.14, 2.26)))
		val map = source.load(preview.tiles.values)
		map.relief.isEmpty() shouldBe true
		map.tiles.keys shouldBe preview.tiles.values.toSet()
		ImageIO.read(preview.render(map).dark.inputStream()).width shouldBe 1000
	}

	test("Fallback images have a light and dark palette even without any basemap") {
		val images = JourneyPreview(LineString(line(2.14, 2.26))).render()
		val day = ImageIO.read(images.light.inputStream())
		val night = ImageIO.read(images.dark.inputStream())
		(day.getRGB(500, 125) and 255 > 190) shouldBe true
		(night.getRGB(500, 125) and 255 < 90) shouldBe true
		night.getRGB(500, 292) and 0xffffff shouldBe mint
		day.getRGB(500, 292) and 0xffffff shouldBe 0x00695F
	}

	test("Only paired previews expose and remove a second object") {
		for (mapped in listOf(true, false)) {
			val key = JourneyPreviewKeys.create(1, mapped)
			JourneyPreviewKeys.all(1, key) shouldBe listOf(key, "$key-light")
			JourneyPreviewKeys.light(2, key) shouldBe null
		}
		JourneyPreviewKeys.all(1, null).isEmpty() shouldBe true
		for (key in listOf("j/1/map-v2-old", "j/1/p-old", "j/1/route-old")) {
			JourneyPreviewKeys.all(1, key) shouldBe listOf(key)
			JourneyPreviewKeys.light(1, key) shouldBe null
		}
	}

	test("Never follow a TileJSON template to another host") {
		val source = PreviewMapSource {
			"""{"tiles":["https://elsewhere.test/planet/test/{z}/{x}/{y}.pbf"]}""".toByteArray()
		}
		shouldThrow<IllegalArgumentException> { source.load(listOf(Tile(1, 0, 0))) }
	}
})

private fun message(block: CodedOutputStream.() -> Unit): ByteArray {
	val buffer = ByteArrayOutputStream()
	CodedOutputStream.newInstance(buffer).apply(block).flush()
	return buffer.toByteArray()
}

// Self-contained protobuf fixtures. No network or third-party map data in CI.
private fun waterTile() = message {
	writeByteArray(3, message {
		writeString(1, "water")
		writeByteArray(2, message {
			writeUInt32(3, 3)
			writeByteArray(4, message {
				for (n in listOf(9, 0, 0, 26, 8192, 0, 0, 8192, 8191, 0, 15)) writeUInt32NoTag(n)
			})
		})
		writeUInt32(5, 4096)
		writeUInt32(15, 2)
	})
}

private fun testFont() = message {
	writeByteArray(1, message {
		for (code in 32..255) writeByteArray(3, message {
			writeUInt32(1, code)
			writeUInt32(7, 10)
		})
	})
}
