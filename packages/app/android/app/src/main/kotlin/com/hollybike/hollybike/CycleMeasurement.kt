package com.hollybike.hollybike

/** Decodes Bluetooth SIG HR, CSC, Cycling Power and indoor bike data.
 * Revolution counters and event clocks wrap independently. The first
 * packet after connecting is a baseline, never a zero-speed sample. */
internal class CycleMeasurement(private val wheelMm: Int) {
    private class Counter(val mask: Long, val hz: Double) {
        private var count = -1L
        private var clock = 0

        fun rate(n: Long, t: Int): Double? {
            val ticks = (t - clock) and 65535
            val revolutions = (n - count) and mask
            val initial = count < 0
            clock = t
            count = n
            if (initial || ticks == 0 || revolutions == 0L) return null
            return revolutions * hz / ticks
        }
    }

    private val crank = Counter(65535, 1024.0)
    private val wheel = Counter(4294967295, 1024.0)
    private val powerCrank = Counter(65535, 1024.0)
    private val powerWheel = Counter(4294967295, 2048.0)

    fun read(id: Int, bytes: ByteArray): Map<String, Number> {
        var i = 0
        fun u8() = bytes[i++].toInt() and 255
        fun u16() = u8() or (u8() shl 8)
        fun u32() = u16().toLong() or (u16().toLong() shl 16)
        val values = mutableMapOf<String, Number>()
        fun power() {
            val watts = u16().toShort().toInt()
            if (watts in -500..5000) values["power"] = watts
        }
        fun heart(rate: Int) {
            if (rate in 1..255) values["heart"] = rate
        }
        fun speed(kph: Double) {
            if (kph in 0.0..250.0) values["speed"] = kph
        }
        fun cadence(rpm: Double) {
            if (rpm in 0.0..255.0) values["cadence"] = kotlin.math.round(rpm).toInt()
        }
        fun revolutions(w: Counter?, c: Counter?) {
            w?.rate(u32(), u16())?.let { speed(it * wheelMm * 0.0036) }
            c?.rate(u16().toLong(), u16())?.let { cadence(it * 60) }
        }
        try {
            when (id) {
                0x2a19 -> u8().takeIf { it <= 100 }?.let { values["battery"] = it }
                0x2a37 -> heart(if ((u8() and 1) != 0) u16() else u8())
                0x2a5b -> {
                    val flags = u8()
                    // Reject an incomplete frame before updating either counter.
                    val size = 1 + (if ((flags and 1) != 0) 6 else 0) + (if ((flags and 2) != 0) 4 else 0)
                    if (bytes.size < size) return emptyMap()
                    revolutions(wheel.takeIf { flags and 1 != 0 }, crank.takeIf { flags and 2 != 0 })
                }
                0x2a63 -> {
                    val flags = u16()
                    power()
                    if (flags and 1 != 0) i++
                    if (flags and 4 != 0) i += 2
                    val size = i + (if ((flags and 16) != 0) 6 else 0) + (if ((flags and 32) != 0) 4 else 0)
                    if (bytes.size < size) return emptyMap()
                    revolutions(powerWheel.takeIf { flags and 16 != 0 }, powerCrank.takeIf { flags and 32 != 0 })
                }
                0x2ad2 -> {
                    val flags = u16()
                    if (flags and 1 == 0) speed(u16() / 100.0)
                    if (flags and 2 != 0) i += 2
                    if (flags and 4 != 0) cadence(u16() / 2.0)
                    if (flags and 8 != 0) i += 2
                    if (flags and 16 != 0) i += 3
                    if (flags and 32 != 0) i += 2
                    if (flags and 64 != 0) power()
                    if (flags and 128 != 0) i += 2
                    if (flags and 256 != 0) i += 5
                    if (flags and 512 != 0) heart(u8())
                }
            }
        } catch (_: IndexOutOfBoundsException) {
            return emptyMap()
        }
        return values
    }
}
