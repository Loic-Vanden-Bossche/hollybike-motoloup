package com.hollybike.hollybike

import kotlin.math.hypot
import kotlin.math.min

/** The IPC contract is a bounded sample. A gap (empty row) always lifts the pen. */
internal data class RidePoint(
    val east: Double,
    val south: Double,
    val height: Double?,
    val start: Boolean,
    val distance: Double,
)

internal fun ridePath(rows: List<*>): List<RidePoint> {
    if (rows.size !in 2..128) return emptyList()
    val result = mutableListOf<RidePoint>()
    var penUp = true
    var east = 0.0
    var north = 0.0
    var distance = 0.0
    for (row in rows) {
        fun read(index: Int) = ((row as? List<*>)?.getOrNull(index) as? Number)?.toDouble()
        val x = read(0)
        val y = read(1)
        if (x == null || y == null || x !in -41000000.0..41000000.0 || y !in -21000000.0..21000000.0) {
            penUp = true
            continue
        }
        val altitude = read(2)?.takeIf { it in -1000.0..12000.0 }
        if (!penUp) distance += hypot(x - east, y - north)
        east = x
        north = y
        result += RidePoint(east, -north, altitude, penUp, distance)
        penUp = false
    }
    return result.takeIf { distance > 1.0 }.orEmpty()
}

internal data class RidePixel(val x: Float, val y: Float, val start: Boolean)

internal fun projectRide(points: List<RidePoint>, width: Int, height: Int): List<RidePixel> {
    if (points.isEmpty()) return emptyList()
    val left = points.minOf { it.east }
    val right = points.maxOf { it.east }
    val top = points.minOf { it.south }
    val bottom = points.maxOf { it.south }
    val scale = min((width - 32) / (right - left), (height - 32) / (bottom - top))
    if (!scale.isFinite() || scale <= 0) return emptyList()
    return points.map {
        RidePixel(
            ((it.east - (left + right) / 2) * scale + width / 2).toFloat(),
            ((it.south - (top + bottom) / 2) * scale + height / 2).toFloat(),
            it.start,
        )
    }
}
