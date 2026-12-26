package com.hollybike.hollybike

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class RidePreferencesTest {
    @Test
    fun firstUseAndCorruptValues() {
        val prefs = RidePreferences.from(emptyMap<String, Any>())
        assertEquals("auto", prefs.mode)
        assertEquals(listOf("distance", "duration", "speed"), prefs.metrics)
        assertTrue(prefs.summary)
        assertTrue(prefs.lockDetails)
        assertTrue(prefs.trace)
        assertEquals(prefs, RidePreferences.from(mapOf(
            "mode" to "removed", "metrics" to listOf(null, "old"),
            "navigationChip" to false, "trace" to "true", "sync" to 0,
        )))
    }

    @Test
    fun normalizeOrderAndRetainKnownValues() {
        val prefs = RidePreferences.from(mapOf(
            "metrics" to listOf("", "altitude", "altitude", 1, "speed", "ascent", "distance"),
            "mode" to "removed", "summary" to false, "lockDetails" to false,
        ))
        assertEquals(listOf("altitude", "speed", "ascent"), prefs.metrics)
        assertEquals("auto", prefs.mode)
        assertFalse(prefs.summary)
        assertFalse(prefs.lockDetails)
        assertEquals(listOf("average"), RidePreferences.from(mapOf("metrics" to "average")).metrics)
    }

    @Test
    fun deviceEncodingAndModePatchPreserveOtherChoices() {
        val prefs = RidePreferences(
            mode = "live", metrics = listOf("average", "duration"),
            promote = false, trackingChip = "duration", navigationChip = "eta",
            trace = true, elevation = true, gps = false, sync = false,
            summary = false, lockDetails = false,
        )
        val stored = prefs.values() + mapOf("version" to 1, "metrics" to "average,duration")
        val restored = RidePreferences.from(stored)
        assertEquals(prefs, restored)
        for (mode in listOf("auto", "minimal", "cockpit", "live")) {
            assertEquals(prefs.copy(mode = mode), RidePreferences.from(restored.values() + ("mode" to mode)))
        }
    }
}
