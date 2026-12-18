package hollybike.api

import hollybike.api.services.journey.JourneyPreview
import hollybike.api.types.journey.*
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import javax.imageio.ImageIO

class JourneyPreviewTest : FunSpec({
	fun line(vararg xs: Double) = xs.map { listOf(it, 45.0, 321.0) }
	fun preview(track: GeoJson) = ImageIO.read(JourneyPreview.render(track).inputStream())
	val mint = 0x55E1C3
	val orange = 0xFF9657

	test("The static preview is a 500 by 300 PNG with a correctly framed long track") {
		val track = LineString(List(10001) { listOf(it / 10000.0, 45.0) })
		val image = preview(FeatureCollection(listOf(Feature(properties = null, geometry = track))))
		image.width shouldBe 500
		image.height shouldBe 300
		image.getRGB(32, 150) and 0xffffff shouldBe mint
		image.getRGB(250, 150) and 0xffffff shouldBe mint
		image.getRGB(468, 150) and 0xffffff shouldBe orange
	}
	test("Disconnected lines do not get connected and waypoints do not change bounds") {
		val track = MultiLineString(listOf(line(0.0, 1.0), line(3.0, 4.0)))
		val image = preview(GeometryCollection(listOf(Point(listOf(120.0, 0.0)), track)))
		image.getRGB(100, 150) and 0xffffff shouldBe mint
		image.getRGB(400, 150) and 0xffffff shouldBe mint
		image.getRGB(250, 150) shouldBe image.getRGB(251, 150)
		(image.getRGB(250, 150) and 0xffffff == mint) shouldBe false
	}
	test("Repeated points, northbound and date-line tracks render correctly") {
		preview(LineString(line(1.0, 1.0))).getRGB(250, 150) and 0xffffff shouldBe orange
		preview(LineString(listOf(listOf(2.0, 45.0), listOf(2.0, 46.0)))).getRGB(250, 32) and 0xffffff shouldBe orange
		preview(LineString(line(179.0, -179.0))).getRGB(468, 150) and 0xffffff shouldBe orange
	}
	test("Empty and invalid tracks cannot create a misleading thumbnail") {
		shouldThrow<IllegalArgumentException> { JourneyPreview.render(LineString(emptyList())) }
		shouldThrow<IllegalArgumentException> { JourneyPreview.render(LineString(line(1.0, Double.NaN))) }
	}
})
