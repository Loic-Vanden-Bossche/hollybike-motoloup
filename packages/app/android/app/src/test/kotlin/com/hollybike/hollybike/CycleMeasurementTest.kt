package com.hollybike.hollybike

import org.junit.Assert.*
import org.junit.Test

class CycleMeasurementTest {
    private val decoder = CycleMeasurement(2100)
    private fun frame(id: Int, vararg data: Int) = decoder.read(id, data.map(Int::toByte).toByteArray())

    @Test
    fun firstPacketIsABaselineAndCounterRolloverIsNotAJump() {
        assertTrue(frame(0x2a5b, 3, 255, 255, 255, 255, 0, 254, 255, 255, 0, 254).isEmpty())
        val after = frame(0x2a5b, 3, 2, 0, 0, 0, 0, 2, 0, 0, 0, 2)
        assertEquals(22.68, after["speed"]!!.toDouble(), .001)
        assertEquals(60, after["cadence"])
        assertTrue(frame(0x2a5b, 3, 2, 0, 0, 0, 0, 2, 0, 0, 0, 2).isEmpty())
    }

    @Test
    fun optionalFieldsSignedPowerAndTruncatedPackets() {
        assertEquals(154, frame(0x2a37, 1, 154, 0)["heart"])
        assertEquals(93, frame(0x2a19, 93)["battery"])
        assertEquals(-10, frame(0x2a63, 0, 0, 246, 255)["power"])
        assertTrue(frame(0x2a63, 32, 0, 21, 0).isEmpty())
        assertTrue(frame(0x2a37, 1, 154).isEmpty())
        assertTrue(frame(0x2a19, 255).isEmpty())
    }

    @Test
    fun indoorBikeAndPowerCrank() {
        val data = frame(0x2ad2, 68, 2, 208, 7, 180, 0, 255, 0, 145)
        assertEquals(20.0, data["speed"])
        assertEquals(90, data["cadence"])
        assertEquals(255, data["power"])
        assertEquals(145, data["heart"])
        frame(0x2a63, 37, 0, 120, 0, 50, 0, 0, 13, 0, 0, 0)
        val crank = frame(0x2a63, 37, 0, 150, 0, 50, 0, 0, 15, 0, 0, 4)
        assertEquals(120, crank["cadence"])
        assertEquals(150, crank["power"])
    }
}
