package com.hollybike.hollybike.auto

import android.content.Context
import java.io.DataInputStream
import java.io.File
import kotlin.math.floor

/** Only a completed download from the current account may supply map data.
 * Constructing this descriptor never opens the download on the host thread. */
internal class AutoOffline private constructor(
    files: File, relative: String,
    private val sizes: Map<*, *>,
) {
    // Android may alias the app data root. Resolve that root on a tile worker,
    // then reject any redirection below it, including a symlinked account.
    private val directory by lazy { File(files.canonicalFile, relative) }

    companion object {
        private val accountId = Regex("[0-9a-f]{64}")
        private val folderId = Regex("ride-[0-9]{1,20}")

        fun read(context: Context, data: Map<*, *>) = read(context.filesDir, data)

        internal fun read(files: File, data: Map<*, *>): AutoOffline? {
            if (data["online"] != false || data["network"] != false) return null
            val account = data["account"] as? String ?: return null
            val folder = data["download"] as? String ?: return null
            val index = data["vectorTiles"] as? Map<*, *> ?: return null
            if (!accountId.matches(account) || !folderId.matches(folder) || index.size !in 1..1400) return null
            return AutoOffline(files, "offline-v1/$account/$folder", index)
        }
    }

    private fun TileId.key() = "v-$z-$x-$y"

    // A partial pack can still contain useful lower-detail vector tiles.
    fun level(focus: World, wanted: Int): Int {
        val top = minOf(wanted, 12)
        for (z in top downTo 7) {
            val n = 1 shl z
            val id = TileId(z, floor(focus.x * n).toInt().mod(n), floor(focus.y * n).toInt())
            if (sizes.containsKey(id.key())) return z
        }
        // A loop's centre may lie outside its downloaded corridor.
        return top
    }

    fun contains(id: TileId) = id.z in 7..12 && sizes.containsKey(id.key())

    /** Called only by the two tile workers. Never read unlisted or redirected files. */
    fun tile(id: TileId): ByteArray {
        require(contains(id))
        val key = id.key()
        val length = (sizes[key] as Number).toLong()
        require(length in 9L..2_000_000L)
        val file = File(directory, key)
        require(file.canonicalFile == file.absoluteFile && file.isFile && file.length() == length)
        return DataInputStream(file.inputStream()).use { input ->
            ByteArray(length.toInt()).also { input.readFully(it) }
        }
    }
}
