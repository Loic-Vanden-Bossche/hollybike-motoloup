package com.hollybike.hollybike.auto

import androidx.car.app.navigation.model.Maneuver
import org.junit.Assert.*
import org.junit.Test

class AutoRideTest {
    @Test fun everyDownloadedTrackIsReachableWithinTheHostRowLimit() {
        assertTrue(trackPage(0, 6, 0).isEmpty())
        for (limit in 1..6) {
            val pages = List(1 + 12 / limit) { trackPage(13, limit, it) }
            assertEquals((0..12).toList(), pages.flatten())
            assertTrue(pages.all { it.count() <= limit })
            assertEquals(pages.first(), trackPage(13, limit, pages.size))
        }
    }

    @Test fun navigationAndRecordingAreSeparate() {
        assertEquals("Journal actif", journalLabel(true, false))
        assertEquals("Guidage seul", journalLabel(false, false))
        assertEquals("Simulation", journalLabel(false, true))
    }

    private val now = 12345678L
    private val frame = mapOf("gps" to "ok", "direction" to "left", "voice" to true)
    private val point = listOf(6.7, 45.1)
    private val path = listOf(point, listOf(6.8, 45.2))
    private val data = mapOf(
        "fixTime" to now, "route" to path, "private" to false, "online" to true,
        "position" to point, "markers" to List(20) { point },
        "turn" to "Tournez à gauche", "road" to "D 12", "turnMeters" to 85,
        "nextTurn" to "Serrez à droite", "nextMeters" to 70, "nextDirection" to "bearRight",
        "remainingMeters" to 4500, "remainingSeconds" to 300, "progress" to .3
    )
    private val ride = AutoRide("a").update(frame, data, now)

    @Test fun positionOnlyAndPrivacyChanges() {
        assertTrue(ride.canGuide && ride.online && ride.voice)
        assertEquals(2, ride.route.size)
        assertEquals(AutoPoint(45.1, 6.7), ride.position)
        assertEquals(16, ride.markers.size)
        val moved = ride.update(frame, data - "route" + ("turnMeters" to 69), now)
        assertSame(ride.route, moved.route)
        assertEquals(69.0, moved.meters)
        val hidden = moved.update(frame, data - "private", now)
        assertTrue(hidden.privateMode && hidden.canGuide)
        assertFalse(hidden.online)
        assertTrue(hidden.route.isEmpty() && hidden.markers.isEmpty())
        assertNull(hidden.road)
        assertNull(hidden.position)
        assertTrue(hidden.update(frame, data - "route", now).route.isEmpty())
    }

    @Test fun liveFeaturesAreBoundedAndNeverLeakedToTheCluster() {
        val live = mapOf(
            "crew" to true, "connected" to true, "riders" to 4, "help" to 1, "lead" to true,
            "trafficAvailable" to true, "traffic" to 1, "weatherEnabled" to true,
            "weather" to "14 °C · Éclaircies", "fuelStop" to "Relais · 2,4 km",
            "beforeReserve" to 16000, "range" to 23500,
            "alerts" to listOf("Danger", "Danger", "Arrêt à vérifier"),
            "pins" to listOf("traffic", "weather", "fuel", "stop", "bogus").map { listOf(6.7, 45.1, it) },
        )
        val members = listOf("help", "lead", "meet", "sweep").map { listOf(6.7, 45.1, it) }
        val update = data + mapOf("live" to live, "markers" to members)
        val active = ride.update(frame + ("alert" to "Danger"), update, now)
            .stationPreview(AutoPoint(45.2, 6.8))
        assertEquals(4, active.live.riders)
        assertEquals(1, active.live.help)
        assertTrue(active.live.connected && active.live.lead)
        assertEquals(listOf(AutoKind.HELP, AutoKind.LEAD, AutoKind.MEET, AutoKind.SWEEP), active.markers.map { it.kind })
        assertEquals(listOf(AutoKind.TRAFFIC, AutoKind.WEATHER, AutoKind.FUEL, AutoKind.STOP), active.live.pins.map { it.kind })
        assertEquals(2, active.live.alerts.size)
        assertEquals(16000.0, active.live.beforeReserve)
        assertEquals("14 °C · Éclaircies", active.live.weather)
        assertNotNull(active.preview)
        val disconnected = active.update(frame, update + ("live" to (live + ("connected" to false))), now)
        assertTrue(disconnected.markers.isEmpty())
        assertEquals(0, disconnected.live.riders)
        val cluster = active.forCluster()
        assertTrue(cluster.canGuide && cluster.position == active.position)
        val hidden = active.update(frame, update + ("private" to true), now).stationPreview(active.preview)
        for (cleared in listOf(cluster, hidden, active.at(now + 10001))) {
            assertNull(cleared.preview)
            assertNull(cleared.alert)
            assertNull(cleared.live.weather)
            assertNull(cleared.live.fuelStop)
            assertTrue(cleared.live.pins.isEmpty() && cleared.markers.isEmpty() && cleared.live.alerts.isEmpty())
        }
        val off = active.update(frame + ("direction" to "off"), update, now)
        assertTrue(off.live.pins.isEmpty())
        assertNull(off.live.beforeReserve)
        assertFalse(off.live.trafficAvailable)
    }

    @Test fun silenceOrInconsistentDataRemovesTheTurnAndTheArrow() {
        assertSame(ride, ride.at(now + 10000))
        for (lost in listOf(
            ride.at(now + 10001),
            ride.update(frame, data - "fixTime", now),
            ride.update(frame, data + ("fixTime" to now + 2500), now),
            ride.update(frame + ("gps" to "lost"), data, now)
        )) {
            assertTrue(lost.stale)
            assertFalse(lost.canGuide)
            assertNull(lost.turn)
            assertNull(lost.position)
            assertNull(lost.road)
            assertNull(lost.remaining)
            assertTrue(lost.markers.isEmpty())
            assertEquals(ride.route, lost.route)
            assertTrue(lost.update(frame, data - "route", now).canGuide)
        }
    }

    @Test fun neverInventATurnOnApproachOrOffRoute() {
        for (mode in listOf("off", "wrong", "gps")) {
            val off = ride.update(frame + ("direction" to mode), data, now)
            assertFalse(off.canGuide)
            assertNull(off.nextTurn)
            assertNull(off.seconds)
            assertNotNull(off.position)
        }
        assertFalse(ride.update(frame + ("pending" to true), data, now).canGuide)
        val finish = frame + ("direction" to "finish")
        assertFalse(ride.update(finish, data, now).arrived)
        assertTrue(ride.update(finish, data + ("progress" to 1.0), now).arrived)
        assertEquals(Maneuver.TYPE_TURN_NORMAL_LEFT, maneuverType("left"))
        assertEquals(Maneuver.TYPE_DESTINATION, maneuverType("finish"))
        assertEquals(Maneuver.TYPE_UNKNOWN, maneuverType("bad"))
    }

    @Test fun malformedGeometryCannotBridgeAGap() {
        val invalid = listOf(point, listOf(Double.NaN, 45), point)
        assertTrue(ride.update(frame, data + ("route" to invalid), now).route.isEmpty())
        assertTrue(ride.update(frame, data + ("route" to List(5001) { point }), now).route.isEmpty())
    }

    @Test fun navigationIntentsNeverTurnASearchBiasIntoADestination() {
        assertEquals(AutoPoint(45.25, 6.3), AutoQuery.parse("geo:45.25,6.3")?.point)
        assertEquals(AutoQuery("Annecy gare", null), AutoQuery.parse("geo:45.25,6.3?q=Annecy+gare"))
        assertEquals(AutoQuery("Col", AutoPoint(45.2, 6.7)), AutoQuery.parse("geo:0,0?q=45.2%2C6.7(Col)"))
        for (invalid in listOf(null, "geo:0,0", "geo:88,32", "geo:1,2?q=%", "geo:0,0?q=%0A",
            "geo:1,2?q=test&q=x", "https://example.org", "geo:1,2?intent=add_a_stop")) {
            assertNull(AutoQuery.parse(invalid))
        }
    }
}
