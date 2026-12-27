package com.hollybike.hollybike.auto

import java.io.File
import java.nio.file.Files
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class AutoOfflineTest {
    @get:Rule val temp = TemporaryFolder()
    private val id = TileId(10, 512, 512)
    private val account = "a".repeat(64)
    private val data = mapOf(
        "account" to account,
        "online" to false,
        "network" to false,
        "download" to "ride-123",
        "vectorTiles" to mapOf("v-10-512-512" to 12),
    )

    @Test fun projectedTilesRequireAnOfflineLegAndAValidAccountScopedDownload() {
        for (invalid in listOf(
            "online" to true, "network" to true, "account" to "../bad",
            "download" to "stage-123", "download" to "ride-123/../ride-234",
            "vectorTiles" to emptyMap<String, Int>(),
        )) assertNull(AutoOffline.read(temp.root, data + invalid))
    }

    @Test fun lowerZoomCoversTheRiderWhenTheDetailedMapIsIncomplete() {
        val offline = checkNotNull(AutoOffline.read(temp.root, data))
        val camera = AutoMapCamera.follow(AutoPoint(0.0, 0.0), MapWindow(0, 0, 800, 480), null, 3.0)
        assertEquals(10, offline.level(camera.focus, 14))
        assertEquals(8, offline.level(camera.focus, 8))
        assertEquals(listOf(id), camera.tiles(800, 480, 1.0, offline).map { it.id })
    }

    @Test fun fileReadsRejectTruncationUnlistedTilesAndSymlinks() {
        val offline = checkNotNull(AutoOffline.read(temp.root, data))
        val folder = temp.newFolder("offline-v1", account, "ride-123")
        val tile = File(folder, "v-10-512-512")
        val bytes = ByteArray(12) { it.toByte() }
        tile.writeBytes(bytes)
        assertArrayEquals(bytes, offline.tile(id))
        assertThrows(IllegalArgumentException::class.java) { offline.tile(id.copy(x = 511)) }
        tile.writeBytes(bytes.copyOf(10))
        assertThrows(IllegalArgumentException::class.java) { offline.tile(id) }
        val foreign = temp.newFile("foreign")
        foreign.writeBytes(bytes)
        Files.delete(tile.toPath())
        Files.createSymbolicLink(tile.toPath(), foreign.toPath())
        assertThrows(IllegalArgumentException::class.java) { offline.tile(id) }
    }
}
