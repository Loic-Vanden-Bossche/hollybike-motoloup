package hollybike.api.services.journey

import com.google.protobuf.CodedInputStream

/** Read length-delimited protobuf messages without reflection or generated classes in native-image. */
internal inline fun ByteArray.fields(read: CodedInputStream.(Int) -> Unit) {
	val input = CodedInputStream.newInstance(this)
	while (!input.isAtEnd) {
		val tag = input.readTag()
		val before = input.totalBytesRead
		input.read(tag)
		if (input.totalBytesRead == before) require(input.skipField(tag))
	}
}

/** Small subset of the OpenMapTiles schema used at thumbnail scale. */
internal class VectorMap {
	private enum class Paint(val dark: Int, val light: Int, val width: Double = 0.0) {
		TOWN(0x233946, 0xF5F1E8), PARK(0x20504C, 0xB4DCC3), FOREST(0x195149, 0x85BCA3),
		WATER(0x1674A0, 0x6CBED6), RIVER(0x197196, 0x58B2CA, 2.8),
		STREET(0x36505C, 0xD5DDD8, 1.25), ROAD(0x4C6570, 0xC0CEC9, 2.2),
		MAIN(0x657D87, 0xFFFDF6, 2.8), HIGHWAY(0x748991, 0xFFFFFF, 3.2), LABEL(0, 0)
	}

	private fun style(layer: String, kind: String): Paint? = when (layer) {
		"water" -> Paint.WATER
		"waterway" -> if (kind in rivers) Paint.RIVER else null
		"landcover", "landuse" -> when (kind) {
			"wood", "forest" -> Paint.FOREST
			"grass", "park", "grassland", "meadow", "scrub", "cemetery" -> Paint.PARK
			"residential", "commercial", "industrial", "retail" -> Paint.TOWN
			else -> null
		}
		"transportation" -> when (kind) {
			"motorway", "trunk" -> Paint.HIGHWAY
			"primary" -> Paint.MAIN
			"secondary", "tertiary" -> Paint.ROAD
			"minor", "residential", "service" -> Paint.STREET
			else -> null
		}
		"place" -> if (kind in places) Paint.LABEL else null
		else -> null
	}

	private data class Shape(val origin: Pixel, val scale: Double, val commands: ByteArray)
	private val shapes = Paint.entries.associateWith { mutableListOf<Shape>() }
	val labels = mutableListOf<Place>()
	private val layers = setOf("water", "waterway", "landcover", "landuse", "transportation", "place")
	private val places = listOf("city", "town", "village", "suburb")
	private val rivers = setOf("river", "canal")

	fun add(tile: ByteArray, origin: Pixel, size: Double) {
		tile.fields { tag -> if (tag == 26) layer(readByteArray(), origin, size) }
	}

	private fun layer(bytes: ByteArray, origin: Pixel, size: Double) {
		var name = ""
		val keys = ArrayList<String>()
		val values = ArrayList<String>()
		val features = ArrayList<ByteArray>()
		var extent = 4096
		bytes.fields { tag ->
			when (tag) {
				10 -> {
					name = readString()
					if (name !in layers) return
				}
				18 -> features.add(readByteArray())
				26 -> keys.add(readString())
				34 -> {
					var text = ""
					readByteArray().fields { if (it == 10) text = readString() }
					values.add(text)
				}
				40 -> extent = readUInt32()
			}
		}
		require(extent in 1..65536)
		for (feature in features) {
			var kind = ""
			var title = ""
			var type = 0
			var geometry: ByteArray? = null
			feature.fields { tag ->
				when (tag) {
					18 -> {
						val tags = CodedInputStream.newInstance(readByteArray())
						while (!tags.isAtEnd) {
							val key = keys[tags.readUInt32()]
							val value = values[tags.readUInt32()]
							when (key) {
								"class" -> kind = value
								"name:fr" -> title = value
								"name", "name:latin" -> if (title.isEmpty()) title = value
							}
						}
					}
					24 -> type = readUInt32()
					34 -> geometry = readByteArray()
				}
			}
			val style = style(name, kind) ?: continue
			val shape = Shape(origin, size / extent, geometry ?: continue)
			if (style == Paint.LABEL && type == 1 && title.length in 2..40) {
				val point = project(shape).firstOrNull()?.first() ?: continue
				labels.add(Place(title, point, places.indexOf(kind)))
			} else if (type == if (style.width > 0) 2 else 3) {
				shapes.getValue(style).add(shape)
			}
		}
	}

	// MVT MoveTo/LineTo share one delta cursor, even across rings. ClosePath is implicit in fill().
	private fun project(shape: Shape): List<List<Pixel>> {
		val input = CodedInputStream.newInstance(shape.commands)
		val paths = mutableListOf<MutableList<Pixel>>()
		var x = 0
		var y = 0
		while (!input.isAtEnd) {
			val command = input.readUInt32()
			val op = command and 7
			if (op == 7) continue
			require(op == 1 || op == 2)
			repeat(command ushr 3) {
				if (op == 1) paths.add(ArrayList())
				x += input.readSInt32()
				y += input.readSInt32()
				paths.last().add(Pixel(shape.origin.x + x * shape.scale, shape.origin.y + y * shape.scale))
			}
		}
		return paths
	}

	fun draw(dark: PreviewCanvas, light: PreviewCanvas) {
		for ((style, features) in shapes) {
			for (shape in features) {
				val paths = project(shape)
				if (style.width == 0.0) {
					dark.fill(paths, style.dark)
					light.fill(paths, style.light)
				} else for (part in paths) {
					dark.road(part, style.width, style.dark)
					if (style == Paint.MAIN || style == Paint.HIGHWAY) {
						light.road(part, style.width + 2.0, 0xACBEBB)
					}
					light.road(part, style.width, style.light)
				}
			}
		}
	}
}
