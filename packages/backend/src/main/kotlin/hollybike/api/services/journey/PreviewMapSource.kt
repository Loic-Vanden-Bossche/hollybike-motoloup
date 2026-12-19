package hollybike.api.services.journey

import kotlinx.coroutines.*
import kotlinx.serialization.json.*
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.IOException
import java.util.concurrent.TimeUnit

internal data class MapData(
	val tiles: Map<Tile, ByteArray>,
	val font: PreviewFont,
	val relief: Map<Tile, PreviewRelief>,
)

/** Public basemap resources only. No account, journey identifier, signed link or GPS trace in the request. */
internal class PreviewMapSource(private val fetch: (String) -> ByteArray = ::download) {
	private val io = Dispatchers.IO.limitedParallelism(3)
	private val cache = LinkedHashMap<String, ByteArray>(16, .75f, true)
	private var size = 0
	private var fetchedAt = 0L
	private var template: String? = null
	private val font by lazy { PreviewFont(fetch("$HOST/fonts/Noto%20Sans%20Bold/0-255.pbf")) }

	@Synchronized
	private fun tileTemplate(): String {
		val now = System.nanoTime()
		template?.let { if (now - fetchedAt < TimeUnit.HOURS.toNanos(6)) return it }
		val planet = Json.parseToJsonElement(fetch("$HOST/planet").decodeToString()).jsonObject
		val url = planet.getValue("tiles").jsonArray.first().jsonPrimitive.content
		require(url.startsWith("$HOST/planet/") && url.endsWith("/{z}/{x}/{y}.pbf"))
		template = url
		fetchedAt = now
		return url
	}

	private fun cachedTile(url: String): ByteArray {
		synchronized(cache) { cache[url]?.let { return it } }
		val data = fetch(url)
		synchronized(cache) {
			size += data.size - (cache.put(url, data)?.size ?: 0)
			while (size > 12 * 1024 * 1024) size -= cache.remove(cache.keys.first())!!.size
		}
		return data
	}

	suspend fun load(tiles: Collection<Tile>): MapData = withContext(io) {
		val url = tileTemplate()
		val parts = tiles.distinct().map { tile ->
			async {
				val path = url.replace("{z}", tile.z.toString()).replace("{x}", tile.x.toString())
					.replace("{y}", tile.y.toString())
				tile to cachedTile(path)
			}
		}
		val normals = async {
			// Relief is optional, but never mix flat and shaded tiles on one map.
			try {
				withTimeoutOrNull(1800L) {
					tiles.distinct().map { tile ->
						async {
							val path = "$NORMALS/${tile.z}/${tile.x}/${tile.y}.png"
							tile to PreviewRelief(cachedTile(path))
						}
					}.awaitAll().toMap()
				}.orEmpty()
			} catch (e: CancellationException) {
				throw e
			} catch (_: Exception) {
				emptyMap()
			}
		}
		MapData(parts.awaitAll().toMap(), font, normals.await())
	}

	private companion object {
		const val HOST = "https://tiles.openfreemap.org"
		const val NORMALS = "https://s3.amazonaws.com/elevation-tiles-prod/normal"
		const val LIMIT = 3 * 1024 * 1024
		val client by lazy {
			OkHttpClient.Builder().followRedirects(false).callTimeout(3, TimeUnit.SECONDS).build()
		}

		fun download(url: String): ByteArray {
			val request = Request.Builder().url(url).header("User-Agent", "HollyBike/route-preview").build()
			return client.newCall(request).execute().use { response ->
				if (!response.isSuccessful) throw IOException("Basemap HTTP ${response.code}")
				val data = response.body.byteStream().readNBytes(LIMIT + 1)
				if (data.isEmpty() || data.size > LIMIT) throw IOException("Invalid basemap size")
				data
			}
		}
	}
}
