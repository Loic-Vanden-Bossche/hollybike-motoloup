package com.hollybike.hollybike.auto

import android.graphics.Path
import android.os.Handler
import android.os.SystemClock
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.EnumMap
import java.util.concurrent.Executors

internal class MapTile(bytes: ByteArray) {
    val paths = EnumMap<TileInk, Path>(TileInk::class.java)
    var vertices = 0
        private set
    val labels = AutoMapTile { ink, move, x, y ->
        val path = paths.getOrPut(ink) { Path() }
        if (move) path.moveTo(x, y) else path.lineTo(x, y)
        vertices++
    }.read(bytes)
}

/** The drawing thread owns all state except the two bounded tile reads.
 * No disk cache, account headers, ride IDs or location query parameters. */
internal class AutoMapTiles(private val handler: Handler, private val changed: () -> Unit) {
    private val cache = LinkedHashMap<TileId, MapTile>(24, .75f, true)
    private var vertices = 0
    private val busy = mutableSetOf<TileId>()
    private val failed = LinkedHashMap<TileId, Long>()
    private val pool = Executors.newFixedThreadPool(2)
    private var template: String? = null
    private var expires = 0L
    private var retry = 0L
    private val connections = mutableSetOf<HttpURLConnection>()
    @Volatile private var enabled = false
    @Volatile private var generation = 0
    private var visible = emptySet<TileId>()

    operator fun get(id: TileId): MapTile? = cache[id]

    fun pause(clear: Boolean = false) {
        if (clear) {
            cache.clear()
            failed.clear()
            retry = 0L
            vertices = 0
        }
        if (!enabled) return
        enabled = false
        visible = emptySet()
        generation++
        busy.clear()
        synchronized(connections) { connections.toList() }.forEach {
            try {
                it.disconnect()
            } catch (_: RuntimeException) {
                // A worker can already have closed this request.
            }
        }
    }

    fun close() {
        pause(clear = true)
        pool.shutdownNow()
    }

    fun request(tiles: List<TileAt>, offline: AutoOffline?) {
        enabled = true
        visible = tiles.mapTo(mutableSetOf()) { it.id }
        val now = SystemClock.elapsedRealtime()
        if (now < retry) return
        val ticket = generation
        for (tile in tiles) {
            if (busy.size >= 2) break
            val id = tile.id
            if (cache.containsKey(id) || now < (failed[id] ?: 0L) || !busy.add(id)) continue
            pool.execute {
                var ready = offline != null
                val result = try {
                    if (offline != null) {
                        MapTile(offline.tile(id))
                    } else {
                        val path = source(ticket).replace("{z}/{x}/{y}", "${id.z}/${id.x}/${id.y}")
                        ready = true
                        MapTile(download(path, 1_500_000, ticket))
                    }
                } catch (_: Exception) {
                    null
                }
                handler.post {
                    if (ticket != generation || !enabled) return@post
                    busy.remove(id)
                    if (result != null) {
                        cache[id] = result
                        vertices += result.vertices
                        // Never evict a visible tile and immediately fetch it again in dense cities.
                        while (cache.size > 24 || vertices > 400_000) {
                            val oldest = cache.keys.firstOrNull { it !in visible } ?: break
                            vertices -= cache.remove(oldest)!!.vertices
                        }
                    } else {
                        failed[id] = SystemClock.elapsedRealtime() + 60_000
                        if (failed.size > 64) failed.remove(failed.keys.first())
                        if (!ready) retry = SystemClock.elapsedRealtime() + 30_000
                    }
                    changed()
                }
            }
        }
    }

    @Synchronized private fun source(ticket: Int): String {
        val now = SystemClock.elapsedRealtime()
        template?.takeIf { now < expires }?.let { return it }
        val metadata = JSONObject(download("https://tiles.openfreemap.org/planet", 300_000, ticket).decodeToString())
        val next = metadata.getJSONArray("tiles").getString(0)
        require(Regex("https://tiles\\.openfreemap\\.org/planet/[\\w.-]+/\\{z}/\\{x}/\\{y}\\.pbf").matches(next))
        template = next
        expires = now + 21_600_000
        return next
    }

    private fun download(url: String, limit: Int, ticket: Int): ByteArray {
        val connection = URL(url).openConnection() as HttpURLConnection
        connection.connectTimeout = 4000
        connection.readTimeout = 5000
        connection.instanceFollowRedirects = false
        connection.useCaches = false
        synchronized(connections) {
            check(enabled && generation == ticket)
            connections.add(connection)
        }
        try {
            check(connection.responseCode == 200)
            connection.inputStream.use { input ->
                val out = ByteArrayOutputStream()
                val block = ByteArray(8192)
                while (true) {
                    check(enabled && generation == ticket)
                    val read = input.read(block)
                    if (read < 0) break
                    require(out.size() + read <= limit)
                    out.write(block, 0, read)
                }
                return out.toByteArray()
            }
        } finally {
            synchronized(connections) { connections.remove(connection) }
            connection.disconnect()
        }
    }
}
