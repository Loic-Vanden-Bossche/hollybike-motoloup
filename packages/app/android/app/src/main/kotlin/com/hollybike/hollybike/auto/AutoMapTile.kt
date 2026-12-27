package com.hollybike.hollybike.auto

import com.google.protobuf.ByteString
import com.google.protobuf.CodedInputStream
import kotlin.math.hypot

/** Only the OpenMapTiles layers useful at a glance. No satellite imagery,
 * POI clutter or surface controls. Layer order doubles as paint order. */
internal enum class TileInk(val day: Int, val night: Int, val stroke: Float = 0f) {
    FOREST(0xc5ddc1, 0x173b38),
    TOWN(0xe9e5db, 0x233440),
    BUILDING(0xc9d0ce, 0x364b59),
    WATER(0x87c9de, 0x10425c),
    RIVER(0x87c9de, 0x10425c, 2f),
    STREET(0xffffff, 0x597180, 3f),
    SECONDARY(0xfffcf4, 0x8097a0, 4.5f),
    MAIN(0xffc48d, 0xc89268, 6f),
}

internal data class MapLabel(val name: String, val x: Float, val y: Float, val rank: Int)

/** Read MVT v2 with protobuf-lite. Selected shapes share a 4096-unit grid.
 * Coordinates stay in the decoder thread until a complete tile is ready. */
internal class AutoMapTile(
    private val point: (ink: TileInk, move: Boolean, x: Float, y: Float) -> Unit,
) {
    private var budget = 120_000
    private val labels = mutableListOf<MapLabel>()

    fun read(bytes: ByteArray): List<MapLabel> {
        CodedInputStream.newInstance(bytes).fields { tag ->
            if (tag == 26) layer(readBytes()) else skipField(tag)
        }
        return labels.sortedBy { it.rank }.take(90)
    }

    private fun layer(raw: ByteString) {
        var name = ""
        var extent = 4096
        var version = 1
        val keys = mutableListOf<String>()
        val values = mutableListOf<String>()
        raw.newCodedInput().fields { tag ->
            when (tag) {
                10 -> name = readString()
                26 -> keys.add(readString())
                34 -> {
                    var value = ""
                    readBytes().newCodedInput().fields { t ->
                        if (t == 10) value = readString() else skipField(t)
                    }
                    values.add(value)
                }
                40 -> extent = readUInt32()
                120 -> version = readUInt32()
                else -> skipField(tag)
            }
            require(keys.size <= 1024 && values.size <= 32_768)
        }
        if (version !in 1..2 || extent !in 1..65536 || name !in layers) return
        val scale = 4096f / extent
        raw.newCodedInput().fields { tag ->
            if (tag != 18) skipField(tag) else {
                var kind = ""
                var local = ""
                var french = ""
                var type = 0
                var geometry = ByteString.EMPTY
                readBytes().newCodedInput().fields { t ->
                    when (t) {
                        18 -> {
                            val tags = readBytes().newCodedInput()
                            while (!tags.isAtEnd) {
                                val key = keys.getOrNull(tags.readUInt32())
                                val value = values.getOrNull(tags.readUInt32()) ?: continue
                                when (key) {
                                    "class" -> kind = value
                                    "name" -> local = value
                                    "name:fr" -> french = value
                                }
                            }
                        }
                        24 -> type = readUInt32()
                        34 -> geometry = readBytes()
                        else -> skipField(t)
                    }
                }
                if (!geometry.isEmpty) feature(name, kind, french.ifBlank { local }, type, geometry, scale)
            }
        }
    }

    private fun feature(layer: String, kind: String, name: String, type: Int, geometry: ByteString, scale: Float) {
        val ink = when (layer) {
            "landcover" -> if (kind == "wood" || kind == "forest") TileInk.FOREST else return
            "landuse" -> if (kind in districts) TileInk.TOWN else return
            "water" -> TileInk.WATER
            "waterway" -> if (kind == "river" || kind == "canal") TileInk.RIVER else return
            "building" -> TileInk.BUILDING
            "transportation" -> when (kind) {
                "motorway", "trunk", "primary" -> TileInk.MAIN
                "secondary", "tertiary" -> TileInk.SECONDARY
                "minor", "residential", "service", "unclassified", "living_street" -> TileInk.STREET
                else -> return
            }
            else -> null
        }
        val rank = when (layer) {
            "place", "mountain_peak" -> places.indexOf(kind)
            "transportation_name" -> 6
            else -> -1
        }
        val label = rank >= 0 && name.length in 1..48 && labels.size < 384
        if (ink == null && !label) return
        if (ink != null && type != if (ink.stroke == 0f) 3 else 2) return
        val input = geometry.newCodedInput()
        var x = 0
        var y = 0
        var longest = 0f
        var candidate: MapLabel? = null
        while (!input.isAtEnd) {
            val command = input.readUInt32()
            val id = command and 7
            val count = command ushr 3
            if (id == 7) continue // Filled contours are implicitly closed.
            require((id == 1 || id == 2) && count in 1..budget)
            budget -= count
            repeat(count) {
                val dx = input.readSInt32()
                val dy = input.readSInt32()
                x += dx
                y += dy
                val px = x * scale
                val py = y * scale
                require(px in -8192f..12288f && py in -8192f..12288f)
                if (ink != null) point(ink, id == 1, px, py)
                if (label && type == 1) candidate = MapLabel(name, px, py, rank)
                if (label && id == 2 && type == 2) {
                    val length = hypot(dx * scale, dy * scale)
                    if (length > longest) {
                        longest = length
                        candidate = MapLabel(name, px - dx * scale / 2, py - dy * scale / 2, rank)
                    }
                }
            }
        }
        candidate?.let { labels.add(it) }
    }

    private inline fun CodedInputStream.fields(read: CodedInputStream.(Int) -> Unit) {
        while (!isAtEnd) {
            val tag = readTag()
            require((tag and 7) != 4)
            read(tag)
        }
    }

    companion object {
        private val layers = setOf("landcover", "landuse", "water", "waterway", "building", "place",
            "mountain_peak", "transportation", "transportation_name")
        private val districts = setOf("residential", "commercial", "industrial")
        private val places = listOf("city", "town", "village", "suburb", "saddle", "hamlet")
    }
}
