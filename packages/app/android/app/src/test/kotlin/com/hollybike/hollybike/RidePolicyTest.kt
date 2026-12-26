package com.hollybike.hollybike

import org.junit.Assert.*
import org.junit.Test

class RidePolicyTest {
    @Test fun oneLayoutPerOwnerAndFallback() {
        assertEquals(RideLayout.METRICS, rideLayout("auto", 37, true, false, true))
        assertEquals(RideLayout.STANDARD, rideLayout("auto", 37, true, false, false))
        assertEquals(RideLayout.STANDARD, rideLayout("auto", 36, true, false, true))
        for (api in 36..37) {
            assertEquals(RideLayout.PROGRESS, rideLayout("auto", api, true, true, true))
            assertEquals(RideLayout.PROGRESS, rideLayout("live", api, false, true, false))
            assertEquals(RideLayout.COCKPIT, rideLayout("auto", api, false, true, false))
            assertEquals(RideLayout.COCKPIT, rideLayout("cockpit", api, false, false, true))
            assertEquals(RideLayout.SIMPLE, rideLayout("auto", api, true, true, true, simple = true))
            assertEquals(RideLayout.SIMPLE, rideLayout("minimal", api, false, false, true))
        }
        assertEquals(RideLayout.STANDARD, rideLayout("live", 35, false, true, true))
        assertEquals(RideLayout.COCKPIT, rideLayout("auto", 24, false, false, true))
        assertEquals(RideLayout.SIMPLE, rideLayout("cockpit", 23, false, false, true))
    }

    @Test fun lockedCardsNeverCarryMetricsProgressOrCustomContent() {
        for (mode in listOf("auto", "live", "minimal", "cockpit")) {
            for (guidance in listOf(true, false)) {
                val layout = rideLayout(mode, 37, mode == "auto", guidance, true, locked = true)
                assertTrue(layout in setOf(RideLayout.SIMPLE, RideLayout.STANDARD))
            }
        }
        assertEquals("", trackingChip(true, true, Signal.OK, true, 2800.0))
        assertEquals("", trackingChip(false, false, Signal.LOST, false, 2800.0))
        assertEquals("GPS", trackingChip(true, true, Signal.LOST, false, 2800.0))
        assertEquals("3 km", trackingChip(true, false, Signal.OK, false, 2800.0))
        assertNull(trackingChip(true, false, Signal.OK, true, 2800.0))
        assertEquals("< 10 m", turnDistance(4.0))
        assertEquals("340 m", turnDistance(343.0))
        assertEquals("1,3 km", turnDistance(1300.0))
    }

    @Test fun lockScreenGuidanceUsesOnlyTheAllowedManeuverDistanceAndGps() {
        val frame = mapOf(
            "direction" to "bearRight", "turnMeters" to 343.0, "gps" to "ok",
            "title" to "Rue privée", "detail" to "Destination", "alert" to "Nom du pilote",
            "summary" to "Rendez-vous", "chip" to "22:34", "etaEpochMs" to 500000L,
            "preview" to listOf(42.0, 6.0), "progress" to 800,
        )
        val useful = PublicGuidance.from(frame, true)
        assertEquals(PublicGuidance("bearRight", Signal.OK, "340 m"), useful)
        assertEquals("340 m", useful.chip)
        assertEquals(PublicGuidance(), PublicGuidance.from(frame, false))
        assertEquals("", PublicGuidance.from(frame, false).chip)

        assertEquals(
            PublicGuidance("gps", Signal.LOST),
            PublicGuidance.from(frame + ("gps" to "lost"), true),
        )
        assertEquals(
            PublicGuidance(signal = Signal.WEAK),
            PublicGuidance.from(frame + mapOf("gps" to "weak", "direction" to "Rue privée"), true),
        )
        assertEquals(
            PublicGuidance("bearRight", Signal.OK, pending = true),
            PublicGuidance.from(frame + ("pending" to true), true),
        )
        assertEquals(
            PublicGuidance("bearRight", Signal.OK),
            PublicGuidance.from(frame + ("turnMeters" to Double.POSITIVE_INFINITY), true),
        )
        assertEquals(
            PublicGuidance("finish"),
            PublicGuidance.from(frame + mapOf("gps" to "lost", "direction" to "finish"), true),
        )
    }

    @Test fun routeMilestonesGiveOnlyStrictlyPositiveSegments() {
        val raw = listOf(202, Double.NaN, 600, 1, 202, 800, -5, 1000, 1001, 400, 900, 920)
        assertEquals(listOf(202, 400, 600, 800, 900), milestones(raw, 200, false))
        assertTrue(milestones(raw, 200, true).isEmpty())
        assertTrue(milestones(raw, null, false).isEmpty())
    }

    @Test fun recordedDistanceAndDurationSurviveLossWhileSpeedAndAltitudeExpire() {
        val state = RideReadings()
        val keys = listOf("duration", "speed", "altitude", "ascent")
        val sample = mapOf(
            "savedAt" to 20000L, "distance" to 2.45, "speed" to 3.2,
            "altitudeMeters" to 206, "durationMs" to 6000L,
        )
        assertFalse(state.stopped(0))
        assertTrue(state.metrics(keys, 0).isEmpty())
        assertTrue(state.read(sample, 9000L, 21000L))
        assertEquals(2000L, state.started)
        assertTrue(state.stopped(9000))
        assertEquals(keys.take(3), state.metrics(keys, 9000).map { it.name })
        assertEquals(Signal.LOST, state.signal(28000))
        assertFalse(state.stopped(28000))
        assertEquals(listOf("duration"), state.metrics(keys, 28000).map { it.name })
        assertEquals("2,5", state.metrics(listOf("speed"), 28000).single().text)
        assertFalse(state.read(sample, 30000L, 21000L))
        val weak = sample + mapOf("savedAt" to 21000L, "speed" to Double.NaN, "approximate" to true)
        assertTrue(state.read(weak, 10000L, 22000L))
        assertFalse(state.stopped(10000L))
        assertEquals(Signal.WEAK, state.signal(10000L))
        assertFalse(state.read(weak + ("distance" to Double.POSITIVE_INFINITY), 1, 1))
    }

    @Test fun geometryLiftsThePenAndFitsRelativeOffsets() {
        val trace = ridePath(listOf(
            listOf(0, 0), listOf(2224, 0, 100.0),
            emptyList<Double>(), listOf(56709, 0, Double.NaN), listOf(58933, 0),
        ))
        assertTrue(trace.last().distance in 4400.0..4500.0)
        assertTrue(trace[2].start)
        assertNull(trace[2].height)
        assertEquals(trace[1].distance, trace[2].distance, 0.01)
        val pixels = projectRide(trace, 320, 120)
        assertTrue(pixels.all { it.x in 15f..305f && it.y == 60f })
        assertTrue(pixels.first().x < pixels.last().x)
        assertTrue(ridePath(List(129) { listOf(it.toDouble(), 0.0) }).isEmpty())
        assertTrue(ridePath(listOf(listOf(3, 5), listOf(3, 5))).isEmpty())
        assertTrue(ridePath(listOf(listOf(3, 5), listOf(3, Double.NaN), listOf(4, 5))).isEmpty())
    }
}
