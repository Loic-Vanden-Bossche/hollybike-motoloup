package com.hollybike.hollybike.auto

import kotlin.math.*

/** Web Mercator world coordinates, east and south positive. Keep doubles until
 * the origin has been subtracted, even on a small handlebar display. */
internal data class World(val x: Double, val y: Double) {
    fun near(at: World) = World(x + round(at.x - x), y)

    companion object {
        fun from(p: AutoPoint): World {
            val lat = Math.toRadians(p.lat.coerceIn(-85.05112878, 85.05112878))
            return World(p.lon / 360 + .5, (.5 - asinh(tan(lat)) / (2 * PI)).coerceIn(0.0, 1.0))
        }
    }
}

internal data class MapWindow(val left: Int, val top: Int, val width: Int, val height: Int) {
    val cx get() = left + width * .5
    val cy get() = top + height * .5
}

internal data class TileId(val z: Int, val x: Int, val y: Int)

/** Drawing origin may be in the adjacent world at the antimeridian. */
internal data class TileAt(val id: TileId, val origin: World, val size: Double)

/** Fixed-width strokes use screen units. Only map geometry rotates. */
internal data class AutoMapCamera(
    val focus: World, val x: Double, val y: Double, val scale: Double, val heading: Double,
) {
    private val c = cos(Math.toRadians(heading))
    private val s = sin(Math.toRadians(heading))

    fun xAt(p: World) = x + ((p.x - focus.x) * c + (p.y - focus.y) * s) * scale
    fun yAt(p: World) = y + ((p.y - focus.y) * c - (p.x - focus.x) * s) * scale
    private fun project(dx: Double, dy: Double) = World(
        focus.x + (dx * c - dy * s) / scale,
        (focus.y + (dy * c + dx * s) / scale).coerceIn(0.0, 1.0),
    )

    fun pan(dx: Double, dy: Double) = copy(focus = project(dx, dy))

    fun zoom(factor: Double, fx: Double = x, fy: Double = y): AutoMapCamera {
        val next = (scale * factor).coerceIn(2048.0, 1_073_741_824.0)
        val shift = 1 - scale / next
        return copy(scale = next, focus = project((fx - x) * shift, (fy - y) * shift))
    }

    /** At most 16 tiles around the active display, nearest first. */
    fun tiles(width: Int, height: Int, density: Double, offline: AutoOffline? = null): List<TileAt> {
        val wanted = floor(log2(scale / (420 * density))).toInt().coerceIn(1, 14)
        val z = offline?.level(focus, wanted) ?: wanted
        val n = 1 shl z
        val corners = listOf(
            project(-x, -y), project(width - x, -y),
            project(-x, height - y), project(width - x, height - y),
        )
        val minX = floor(corners.minOf { it.x } * n).toInt()
        val maxX = floor(corners.maxOf { it.x } * n).toInt()
        val minY = floor(corners.minOf { it.y } * n).toInt().coerceAtLeast(0)
        val maxY = floor(corners.maxOf { it.y } * n).toInt().coerceAtMost(n - 1)
        return buildList {
            for (i in minX..maxX) for (j in minY..maxY) {
                val key = TileId(z, i.mod(n), j)
                if (offline == null || offline.contains(key)) {
                    add(TileAt(key, World(i.toDouble() / n, j.toDouble() / n), scale / n))
                }
            }
        }.sortedBy {
            hypot((it.origin.x - focus.x) * n + .5, (it.origin.y - focus.y) * n + .5)
        }.take(16)
    }

    companion object {
        fun follow(location: AutoPoint, view: MapWindow, bearing: Double?, speed: Double?): AutoMapCamera {
            val range = 235 + 12 * (speed ?: 0.0).coerceIn(0.0, 40.0)
            val worldMetres = 40075016.69 * cos(Math.toRadians(location.lat))
            val scale = (view.height * worldMetres / range).coerceIn(2048.0, 1_073_741_824.0)
            return AutoMapCamera(
                World.from(location), view.cx, view.top + view.height * (if (bearing != null) .68 else .5),
                scale, bearing ?: 0.0,
            )
        }

        fun fit(points: List<World>, view: MapWindow): AutoMapCamera? {
            if (points.isEmpty()) return null
            val left = points.minOf { it.x }
            val top = points.minOf { it.y }
            val right = points.maxOf { it.x }
            val bottom = points.maxOf { it.y }
            val scale = .76 * min(view.width / (right - left), view.height / (bottom - top))
            return AutoMapCamera(
                World((left + right) * .5, (top + bottom) * .5),
                view.cx, view.cy, scale.coerceIn(2048.0, 67_108_864.0), 0.0,
            )
        }
    }
}

/** Progress is along the active leg, not the closest segment of a loop. */
internal class AutoMapLine(val source: List<AutoPoint>) {
    val points = ArrayList<World>(source.size)
    val distances = DoubleArray(source.size)

    init {
        source.forEachIndexed { index, point ->
            val w = World.from(point)
            val prev = points.lastOrNull()
            if (prev == null) points.add(w) else {
                val p = w.near(prev)
                points.add(p)
                distances[index] = distances[index - 1] + hypot(p.x - prev.x, p.y - prev.y) *
                    cos(Math.toRadians((source[index - 1].lat + point.lat) * .5))
            }
        }
    }
}
