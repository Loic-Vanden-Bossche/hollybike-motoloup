package hollybike.api.services.season

import java.io.ByteArrayOutputStream
import kotlin.math.*

// FIT 1/2 activity files. Definitions are local to the file, including architecture,
// developer fields and the previous timestamp for compressed record messages.
internal object SeasonFit {
    private const val EPOCH = 631065600L
    private const val SCALE = 2147483648.0 / 180
    private const val LIMIT = 4 * 1024 * 1024

    private fun crc(bytes: ByteArray, end: Int = bytes.size): Int {
        var c = 0
        for (i in 0 until end) {
            c = c xor (bytes[i].toInt() and 255)
            repeat(8) { c = if (c and 1 == 1) (c ushr 1) xor 0xa001 else c ushr 1 }
        }
        return c
    }

    private data class Field(val id: Int, val size: Int, val type: Int)
    private data class Definition(val global: Int, val big: Boolean, val fields: List<Field>)

    private class Input(val raw: ByteArray) {
        var pos = 0
        fun byte(): Int {
            require(pos < raw.size)
            return raw[pos++].toInt() and 255
        }
        fun int(n: Int, big: Boolean = false): Long {
            var value = 0L
            for (i in 0 until n) value = value or (byte().toLong() shl (8 * if (big) n - i - 1 else i))
            return value
        }
        fun field(f: Field, big: Boolean): Long? {
            val kind = f.type and 31
            if (f.size !in setOf(1,2,4) || kind !in setOf(0,1,2,3,4,5,6,10,11,12)) {
                pos += f.size
                return null
            }
            val v = int(f.size, big)
            val limit = 1L shl (8 * f.size)
            return when (kind) {
                1,3,5 -> if (v == limit/2 - 1) null else if (v >= limit/2) v - limit else v
                10,11,12 -> v.takeIf { it != 0L }
                else -> v.takeIf { it < limit - 1 }
            }
        }

        fun definition(extra: Boolean): Definition {
            byte()
            val architecture = byte()
            require(architecture in 0..1)
            val big = architecture == 1
            val global = int(2, big).toInt()
            val fields = List(byte()) { Field(byte(), byte(), byte()) }.toMutableList()
            if (extra) repeat(byte()) {
                byte()
                fields.add(Field(-1, byte(), -1))
                byte()
            }
            require(fields.isNotEmpty() && fields.all { it.size > 0 })
            return Definition(global, big, fields)
        }
    }

    fun decode(bytes: ByteArray): FitActivity = with(Input(bytes)) {
        require(bytes.size in 15..LIMIT)
        val header = byte()
        require(header in setOf(12, 14) && byte().ushr(4) <= 2)
        int(2)
        val length = int(4)
        require(length + header + 2 == bytes.size.toLong() && bytes.decodeToString(8,12) == ".FIT")
        pos = 12
        if (header == 14) require(int(2) == 0L || crc(bytes, 14) == 0)
        require(crc(bytes) == 0)
        val end = bytes.size - 2
        val defs = arrayOfNulls<Definition>(16)
        val records = mutableListOf<Pair<Long, SeasonSample>>()
        var time: Long? = null
        var type: Int? = null
        var device: String? = null
        var product: String? = null
        var summary: Map<Int,Long>? = null
        var count = 0
        while (pos < end) {
            require(++count <= 200000)
            val h = byte()
            if (h and 0xc0 == 0x40) {
                defs[h and 15] = definition(h and 0x20 != 0)
                continue
            }
            val compressed = h and 0x80 != 0
            val def = requireNotNull(defs[if (compressed) (h ushr 5) and 3 else h and 15])
            val fields = mutableMapOf<Int,Long>()
            var label: String? = null
            if (compressed) {
                val previous = requireNotNull(time)
                val next = (previous and 31L.inv()) or (h and 31).toLong()
                fields[253] = if (next < previous) next + 32 else next
            }
            for (f in def.fields) {
                if (f.id == 253 && compressed) continue
                require(pos + f.size <= end)
                if (f.type and 31 == 7 && (def.global == 0 && f.id == 8 || def.global == 23 && f.id == 27)) {
                    label = bytes.decodeToString(pos, pos + f.size).substringBefore('\u0000')
                        .filterNot(Char::isISOControl).trim().take(80).ifBlank { null }
                }
                field(f, def.big)?.let { fields[f.id] = it }
            }
            val stamp = fields[253]
            if (stamp != null) time = stamp
            when (def.global) {
                0 -> {
                    require(type == null)
                    type = fields[0]?.toInt()
                    device = label
                    if (fields[1] != null && fields[2] != null) product = "FIT ${fields[1]} · ${fields[2]}"
                }
                23 -> if (fields[0] == 0L && label != null) device = label
                18 -> {
                    require(summary == null) // A multisport session cannot be attributed to one bike.
                    summary = fields
                }
                20 -> {
                    require(stamp != null && stamp in 0..4294967294L && records.size < 30000)
                    val lat = fields[0]?.div(SCALE)?.takeIf { it in -90.0..90.0 }
                    val lon = fields[1]?.div(SCALE)?.takeIf { it in -180.0..180.0 }
                    val meters = fields[5]?.let { (it/100.0).roundToInt() }
                    require(meters == null || meters in 0..5000000)
                    records.add(stamp to SeasonSample(0, meters, lon?.takeIf { lat != null },
                        lat?.takeIf { lon != null }, (fields[78] ?: fields[2])?.let { it / 5.0 - 500 },
                        fields[4]?.toInt(), (fields[73] ?: fields[6])?.times(.0036), fields[7]?.toInt(), fields[3]?.toInt()))
                }
            }
        }
        require(pos == end && type == 4)
        val s = requireNotNull(summary)
        val start = requireNotNull(s[2])
        val startMs = (start + EPOCH) * 1000
        require(startMs in 946684800000L..4102444799999L)
        val duration = s[7]?.let { (it/1000.0).roundToInt() } ?: (requireNotNull(s[253])-start).toInt()
        val meters = s[9]?.let { (it/100.0).roundToInt() } ?: records.lastOrNull()?.second?.meters
        require(duration in 1..604800 && (meters == null || meters in 0..5000000))
        val indoor = s[6] == 6L
        val activity = when (s[5]) {
            22L -> "moto"
            2L -> when (s[6]) {
                7L -> "road"
                8L, 9L, 47L -> "mtb"
                11L, 46L -> "gravel"
                49L -> "hybrid"
                else -> "leisure"
            }
            else -> throw IllegalArgumentException()
        }
        var previous = 0
        val samples = records.map { (stamp, point) ->
            require(stamp in start..start + duration + 1)
            val t = (stamp - start).toInt()
            require(t in previous..duration+1)
            previous = t
            point.copy(seconds = min(t,duration), lon = if (indoor) null else point.lon, lat = if (indoor) null else point.lat)
        }
        FitActivity(startMs, duration, meters, activity, device ?: product, samples, indoor)
    }

    private class Output : ByteArrayOutputStream() {
        fun number(n: Long, size: Int) = repeat(size) { write((n ushr (8*it)).toInt() and 255) }
        fun define(local: Int, global: Int, vararg fields: Pair<Int, Int>) {
            write(64 + local)
            number(0, 2)
            number(global.toLong(), 2)
            write(fields.size)
            for ((id, type) in fields) {
                write(id)
                write(when (type) { 0x84 -> 2; 0x86,0x85,0x8c -> 4; 7 -> 16; else -> 1 })
                write(type)
            }
        }
        fun text(value: String) = write(value.encodeToByteArray().copyOf(16))
        fun position(v: Double?) = number(v?.let { (it*SCALE).roundToLong().coerceIn(-2147483648L,2147483646L) } ?: 2147483647,4)
        fun distance(m: Int?) = number(m?.times(100L) ?: -1, 4)
    }

    fun encode(ride: FitActivity, course: Boolean): ByteArray {
        require(ride.seconds in 1..604800 && ride.samples.size <= 30000)
        if (course) require(!ride.indoor && ride.samples.count { it.lon != null && it.lat != null } >= 2)
        val start = ride.start / 1000 - EPOCH
        val end = start + ride.seconds
        require(start in 1..4294967294L && end < 4294967295L)
        val sport = if (ride.activity == "moto") 22 else 2
        val sub = when {
            ride.indoor -> 6
            ride.activity == "road" -> 7
            ride.activity == "mtb" -> 8
            ride.activity == "gravel" -> 46
            ride.activity == "hybrid" -> 49
            else -> 0
        }
        val payload = Output().apply {
            define(0, 0, 0 to 0, 1 to 0x84, 2 to 0x84, 3 to 0x8c, 4 to 0x86, 8 to 7)
            write(0); write(if (course) 6 else 4); number(255,2); number(1,2)
            // Software serial "HBK1". Never disclose the tracker or phone identifier.
            number(0x48424B31L,4); number(start,4); text("HollyBike")
            if (course) {
                define(1,31,4 to 0, 7 to 0, 5 to 7)
                write(1); write(sport); write(sub); text("HollyBike")
            }
            fun lap() {
                define(2,19,253 to 0x86, 254 to 0x84, 0 to 0, 1 to 0, 2 to 0x86, 7 to 0x86, 8 to 0x86, 9 to 0x86, 25 to 0)
                write(2); number(end,4); number(0,2); write(9); write(1); number(start,4)
                repeat(2) { number(ride.seconds*1000L,4) }
                distance(ride.meters); write(sport)
            }
            if (course) lap()
            define(3,21,253 to 0x86, 0 to 0, 1 to 0, 4 to 2)
            write(3); number(start,4); write(0); write(0); write(0)
            define(4,20,253 to 0x86, 0 to 0x85, 1 to 0x85, 2 to 0x84, 3 to 2, 4 to 2,
                5 to 0x86, 6 to 0x84, 7 to 0x84)
            for (p in ride.samples) {
                write(4); number(start + p.seconds,4)
                position(p.lat.takeUnless { ride.indoor }); position(p.lon.takeUnless { ride.indoor })
                number(p.altitude?.let { ((it+500)*5).roundToLong().takeIf { v -> v in 0..65534 } } ?: -1L,2)
                write(p.heart?.takeUnless { course } ?: 255)
                write(p.cadence?.takeUnless { course } ?: 255)
                distance(p.meters)
                number(p.speed?.let { (it/.0036).roundToLong().takeIf { v -> v in 0..65534 } } ?: -1L,2)
                number(p.power?.takeIf { !course && it in 0..65534 }?.toLong() ?: -1L,2)
            }
            write(3); number(end,4); write(0); write(4); write(0)
            if (!course) {
                lap()
                define(5,18,253 to 0x86, 254 to 0x84, 0 to 0, 1 to 0, 2 to 0x86, 5 to 0, 6 to 0,
                    7 to 0x86, 8 to 0x86, 9 to 0x86, 25 to 0x84, 26 to 0x84)
                write(5); number(end,4); number(0,2); write(8); write(1); number(start,4); write(sport); write(sub)
                repeat(2) { number(ride.seconds*1000L,4) }
                distance(ride.meters); number(0,2); number(1,2)
                define(6,34,253 to 0x86, 0 to 0x86, 1 to 0x84, 2 to 0, 3 to 0, 4 to 0)
                write(6); number(end,4); number(ride.seconds*1000L,4); number(1,2); write(0); write(26); write(1)
            }
        }.toByteArray()
        return Output().apply {
            write(14); write(0x20); number(2100,2); number(payload.size.toLong(),4)
            write(".FIT".encodeToByteArray()); number(crc(toByteArray()).toLong(),2)
            write(payload); number(crc(toByteArray()).toLong(),2)
        }.toByteArray()
    }
}
