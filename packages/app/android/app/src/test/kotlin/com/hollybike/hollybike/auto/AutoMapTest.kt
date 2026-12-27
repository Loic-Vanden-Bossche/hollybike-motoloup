package com.hollybike.hollybike.auto

import com.google.protobuf.CodedOutputStream
import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayOutputStream

class AutoMapTest {
    private val point = AutoPoint(45.06, 6.4)
    private val offsetArea = MapWindow(432, 12, 618, 450)

    @Test fun labelsAvoidProjectedRouteAndLeaderLinesWithoutBlockingAnEntireLoop() {
        val grid = AutoLabelGrid()
        grid.reset(offsetArea)
        grid.add(1050f, 462f, 432f, 12f)
        assertTrue(grid.intersects(720f, 230f, 760f, 244f))
        assertFalse(grid.intersects(720f, 90f, 760f, 115f))
        grid.add(400f, 100f, 1200f, 100f)
        assertTrue(grid.intersects(720f, 90f, 760f, 115f))
        assertTrue(grid.intersects(1045f, 90f, 1050f, 115f))
        grid.reset(offsetArea)
        assertFalse(grid.intersects(720f, 90f, 760f, 115f))
        grid.add(738f, -1000f, 738f, 1800f)
        assertTrue(grid.intersects(720f, 90f, 760f, 115f))
        assertFalse(grid.intersects(790f, 90f, 810f, 115f))
    }

    @Test fun headingUpLeavesMoreRoomAheadAndUsesOnlyTheHostsSafeArea() {
        val camera = AutoMapCamera.follow(point, offsetArea, 90.0, 5.0)
        val dueEast = World.from(point.copy(lon = point.lon + .001))
        assertEquals(741.0, camera.xAt(dueEast), 1e-5)
        assertTrue(camera.yAt(dueEast) < camera.y)
        assertEquals(318.0, camera.y, 1e-5)
        val fast = AutoMapCamera.follow(point, offsetArea, 90.0, 25.0)
        assertTrue(fast.scale < camera.scale)
        val stopped = AutoMapCamera.follow(point, offsetArea, null, null)
        assertEquals(offsetArea.cy, stopped.y, 1e-5)
    }

    @Test fun pinchKeepsTheFocalPointAndDragFollowsTheScreenAxes() {
        val camera = AutoMapCamera.follow(point, offsetArea, 110.0, 14.0)
        val position = World.from(point.copy(lon = point.lon + .001))
        val x = camera.xAt(position)
        val y = camera.yAt(position)
        val zoomed = camera.zoom(1.7, x, y)
        assertEquals(x, zoomed.xAt(position), 1e-5)
        assertEquals(y, zoomed.yAt(position), 1e-5)
        val shifted = zoomed.pan(52.0, -36.0)
        assertEquals(x - 52, shifted.xAt(position), 1e-5)
        assertEquals(y + 36, shifted.yAt(position), 1e-5)
    }

    @Test fun dateLineAndClosedLoopsUseTheShortSpanAndOrderedDistances() {
        val a = AutoPoint(45.0, 179.999)
        val b = AutoPoint(45.0, -179.999)
        val line = AutoMapLine(listOf(a, b, a))
        assertEquals(line.distances[1] * 2, line.distances.last(), 1e-10)
        assertTrue(line.distances[1] in 1e-7..1e-4)
        val camera = checkNotNull(AutoMapCamera.fit(line.points, offsetArea))
        assertTrue(camera.xAt(line.points[0]) > offsetArea.left)
        assertTrue(camera.xAt(line.points[1]) < offsetArea.left + offsetArea.width)
        val tiles = camera.tiles(1080, 480, 1.0)
        assertTrue(tiles.size in 2..16)
        assertTrue(tiles.any { it.id.x == 0 })
        assertTrue(tiles.any { it.id.x == (1 shl it.id.z) - 1 })
        assertTrue(tiles.all { it.id.z <= 14 && it.id.y in 0 until (1 shl it.id.z) })
        assertNull(AutoMapCamera.fit(emptyList(), offsetArea))
    }

    private fun proto(write: CodedOutputStream.() -> Unit): ByteArray {
        val out = ByteArrayOutputStream()
        CodedOutputStream.newInstance(out).apply { write(); flush() }
        return out.toByteArray()
    }

    private fun tile(geometry: ByteArray): ByteArray = proto {
        writeByteArray(3, proto {
            writeUInt32(15, 2)
            writeString(1, "transportation")
            writeByteArray(2, proto {
                writeByteArray(2, byteArrayOf(0, 0))
                writeUInt32(3, 2)
                writeByteArray(4, geometry)
            })
            writeString(3, "class")
            writeByteArray(4, proto { writeString(1, "primary") })
            writeUInt32(5, 2048)
        })
    }

    @Test fun mvtRespectsLayerExtentSignedDeltasAndSeparateContours() {
        val points = mutableListOf<Triple<Boolean, Float, Float>>()
        AutoMapTile { ink, move, x, y ->
            assertEquals(TileInk.MAIN, ink)
            points += Triple(move, x, y)
        }.read(tile(byteArrayOf(9, 8, 10, 10, 2, 1, 9, 4, 6, 10, 5, 1)))
        assertEquals(listOf(Triple(true, 8f, 10f), Triple(false, 10f, 8f),
            Triple(true, 14f, 14f), Triple(false, 8f, 12f)), points)
    }

    @Test fun rejectsOversizedMvtCommandsBeforeAllocatingPaths() {
        val huge = proto { writeUInt32NoTag((1_000_000 shl 3) or 2) }
        assertThrows(IllegalArgumentException::class.java) {
            AutoMapTile { _, _, _, _ -> fail() }.read(tile(huge))
        }
    }
}
