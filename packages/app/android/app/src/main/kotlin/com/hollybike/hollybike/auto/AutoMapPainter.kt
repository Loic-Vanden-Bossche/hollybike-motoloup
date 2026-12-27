package com.hollybike.hollybike.auto

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import kotlin.math.*

/** Only map content goes on the surface. The host lays out all instructions
 * and controls, including when projected into a split-screen viewport. */
internal class AutoMapPainter {
    private val pen = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        strokeJoin = Paint.Join.ROUND
        strokeCap = Paint.Cap.ROUND
        textAlign = Paint.Align.CENTER
        typeface = Typeface.DEFAULT_BOLD
    }
    private val trace = Path()
    private val done = Path()
    private val arrow = Path().apply {
        moveTo(0f, -23f)
        lineTo(16f, 16f)
        lineTo(0f, 9f)
        lineTo(-16f, 16f)
        close()
    }
    private val storm = Path().apply {
        moveTo(-1f, -9f); lineTo(-7f, 1f); lineTo(-1f, 1f)
        lineTo(-3f, 9f); lineTo(7f, -2f); lineTo(1f, -2f)
        lineTo(4f, -9f); close()
    }
    private val warning = Path().apply {
        moveTo(0f, -12f); lineTo(12f, 9f); lineTo(-12f, 9f); close()
    }
    private data class Pin(
        val kind: AutoKind, val x: Float, val y: Float, val box: RectF, var count: Int = 1,
    )
    private val pins = mutableListOf<Pin>()
    private val occupied = mutableListOf<RectF>()
    private val names = mutableSetOf<String>()
    private val labelGrid = AutoLabelGrid()
    private var dp = 1f
    private var night = false

    private fun pen(color: Int, stroke: Float = 0f) = pen.apply {
        this.color = color or Color.BLACK
        style = if (stroke > 0) Paint.Style.STROKE else Paint.Style.FILL
        strokeWidth = stroke
    }

    fun draw(
        canvas: Canvas, density: Float, dark: Boolean, view: MapWindow, camera: AutoMapCamera?,
        line: AutoMapLine, ride: AutoRide?, tiles: AutoMapTiles,
    ) {
        night = dark
        dp = density.coerceAtMost((min(view.width, view.height) / 135f).coerceAtLeast(.75f))
        canvas.drawColor(if (night) 0xff142732.toInt() else 0xffeff0e5.toInt())
        if (camera == null || ride == null || ride.privateMode) return
        val offline = ride.offline.takeUnless { ride.online }
        val ids = camera.tiles(canvas.width, canvas.height, density.toDouble(), offline)
        if (ride.online || offline != null) tiles.request(ids, offline)
        val ready = ids.mapNotNull { at -> tiles[at.id]?.let { at to it } }
        for ((at, tile) in ready) tile(canvas, camera, at, tile)
        occupied.clear()
        names.clear()
        labelGrid.reset(view)
        val location = ride.position?.let { World.from(it).near(camera.focus) }
        if (location != null) {
            val x = camera.xAt(location).toFloat()
            val y = camera.yAt(location).toFloat()
            occupied.add(RectF(x - 30 * dp, y - 30 * dp, x + 30 * dp, y + 30 * dp))
        }
        val destination = ride.destination?.let { World.from(it).near(camera.focus) }
        if (destination != null) {
            val x = camera.xAt(destination).toFloat()
            val y = camera.yAt(destination).toFloat()
            occupied.add(RectF(x - 11 * dp, y - 11 * dp, x + 11 * dp, y + 11 * dp))
        }
        // Keep the attribution away from the rider, including when panning.
        val credit = if (ready.isEmpty()) null else {
            val left = view.left.toFloat()
            val bottom = (view.top + view.height).toFloat()
            val strip = RectF(left, bottom - 19 * dp, left + view.width, bottom)
            if (occupied.any { RectF.intersects(it, strip) }) {
                strip.offsetTo(left, view.top.toFloat())
                if (location != null && RectF.intersects(occupied.first(), strip)) {
                    strip.offsetTo(left, bottom - strip.height())
                }
            }
            occupied.add(strip)
            strip
        }
        placePins(camera, view, ride)
        route(canvas, camera, line, ride.progress ?: 0.0)
        for (pin in pins) {
            if (pin.x == pin.box.centerX() && pin.y == pin.box.centerY()) continue
            labelGrid.add(pin.x, pin.y, pin.box.centerX(), pin.box.centerY())
            canvas.drawLine(pin.x, pin.y, pin.box.centerX(), pin.box.centerY(), pen(Color.WHITE, 4 * dp))
            canvas.drawLine(pin.x, pin.y, pin.box.centerX(), pin.box.centerY(), pen(0x102630, 2 * dp))
        }
        for ((at, tile) in ready) labels(canvas, view, camera, at, tile)
        if (destination != null) {
            val x = camera.xAt(destination).toFloat()
            val y = camera.yAt(destination).toFloat()
            canvas.drawCircle(x, y, 10 * dp, pen(0x102630))
            canvas.drawCircle(x, y, 8 * dp, pen(Color.WHITE))
            canvas.drawCircle(x, y, 5 * dp, pen(0xe86b22))
        }
        for (pin in pins) drawPin(canvas, pin)
        if (location != null && !ride.stale) {
            canvas.save()
            canvas.translate(camera.xAt(location).toFloat(), camera.yAt(location).toFloat())
            canvas.scale(dp, dp)
            if (ride.bearing != null) {
                canvas.rotate((ride.bearing - camera.heading).toFloat())
                canvas.drawPath(arrow, pen(Color.WHITE, 7f))
                canvas.drawPath(arrow, pen(0x09232d, 4f))
                canvas.drawPath(arrow, pen(0xff9a52))
            } else {
                canvas.drawCircle(0f, 0f, 14f, pen(Color.WHITE))
                canvas.drawCircle(0f, 0f, 12f, pen(0x09232d))
                canvas.drawCircle(0f, 0f, 9f, pen(0xff9a52))
            }
            canvas.restore()
        }
        if (credit != null) attribution(canvas, credit)
    }

    // Reserve room before town labels. Keep the rider arrow, attribution
    // and destination clear, even under the host's split-screen controls.
    private fun placePins(c: AutoMapCamera, view: MapWindow, ride: AutoRide) {
        pins.clear()
        if (ride.stale || ride.arrived) return
        val markers = ride.markers + ride.live.pins +
            listOfNotNull(ride.preview?.let { AutoMarker(it, AutoKind.PREVIEW) })
        for (marker in markers.sortedBy { it.kind.ordinal }) {
            val point = World.from(marker.point).near(c.focus)
            val x = c.xAt(point).toFloat()
            val y = c.yAt(point).toFloat()
            if (x < view.left || y < view.top || x > view.left + view.width || y > view.top + view.height) continue
            val radius = 16 * dp
            val box = RectF(x - radius, y - radius, x + radius, y + radius)
            val rider = marker.kind == AutoKind.RIDER
            if (rider) {
                val group = pins.firstOrNull { it.kind == AutoKind.RIDER && RectF.intersects(it.box, box) }
                if (group != null) {
                    group.count++
                    continue
                }
            }
            // Only high-priority markers can use a short leader. Ordinary
            // riders are grouped at their actual projected position.
            for (slot in 0..(if (rider) 0 else 4)) {
                val dx = when (slot) { 1 -> 46; 2 -> -46; else -> 0 }
                val dy = when (slot) { 3 -> -46; 4 -> 46; else -> 0 }
                box.offsetTo(x + dx * dp - radius, y + dy * dp - radius)
                if (box.left < view.left || box.right > view.left + view.width ||
                    box.top < view.top || box.bottom > view.top + view.height ||
                    occupied.any { RectF.intersects(it, box) }) continue
                pins.add(Pin(marker.kind, x, y, box))
                occupied.add(box)
                break
            }
        }
    }

    private fun drawPin(canvas: Canvas, pin: Pin) {
        canvas.save()
        canvas.translate(pin.box.centerX(), pin.box.centerY())
        canvas.scale(dp, dp)
        val ink = 0x09232d
        val color = when (pin.kind) {
            AutoKind.HELP -> 0xc42239
            AutoKind.WEATHER -> 0x6546ad
            AutoKind.RIDER -> 0x2366b5
            AutoKind.FUEL, AutoKind.MEET, AutoKind.LEAD -> 0x53f1ce
            else -> 0xffaa60
        }
        if (pin.kind == AutoKind.TRAFFIC) {
            canvas.drawPath(warning, pen(ink, 5f))
            canvas.drawPath(warning, pen(Color.WHITE, 2.5f))
            canvas.drawPath(warning, pen(color))
        } else {
            val r = if (pin.kind == AutoKind.RIDER && pin.count == 1) 8f else 14f
            canvas.drawCircle(0f, 0f, r, pen(ink))
            canvas.drawCircle(0f, 0f, r - 1.5f, pen(Color.WHITE))
            canvas.drawCircle(0f, 0f, r - 3f, pen(color))
        }
        when (pin.kind) {
            AutoKind.RIDER -> if (pin.count > 1) {
                pen.textSize = 14f
                canvas.drawText(pin.count.toString(), 0f, 5f, pen(Color.WHITE))
            }
            AutoKind.HELP, AutoKind.TRAFFIC -> {
                val urgent = pin.kind == AutoKind.HELP
                val foreground = if (urgent) Color.WHITE else ink
                canvas.drawLine(0f, if (urgent) -6f else -4f, 0f, 1f, pen(foreground, 3f))
                canvas.drawCircle(0f, 5f, 1.6f, pen(foreground))
            }
            AutoKind.LEAD, AutoKind.SWEEP -> {
                if (pin.kind == AutoKind.SWEEP) canvas.rotate(180f)
                for (y in -6..0 step 6) {
                    canvas.drawLine(-5f, y + 4f, 0f, y.toFloat(), pen(ink, 2.5f))
                    canvas.drawLine(5f, y + 4f, 0f, y.toFloat(), pen(ink, 2.5f))
                }
            }
            AutoKind.STOP, AutoKind.PAUSE -> {
                canvas.drawLine(-3f, -5f, -3f, 5f, pen(ink, 3f))
                canvas.drawLine(3f, -5f, 3f, 5f, pen(ink, 3f))
            }
            AutoKind.WEATHER -> canvas.drawPath(storm, pen(Color.WHITE))
            AutoKind.FUEL, AutoKind.PREVIEW -> {
                canvas.drawRoundRect(-6f, -7f, 2f, 6f, 1f, 1f, pen(ink))
                canvas.drawRect(-4.5f, -5f, .5f, -2f, pen(color))
                canvas.drawLine(-7f, 6f, 3f, 6f, pen(ink, 1.8f))
                canvas.drawLine(4f, -5f, 6f, -2f, pen(ink, 2f))
                canvas.drawLine(6f, -2f, 6f, 3f, pen(ink, 2f))
                canvas.drawLine(6f, 3f, 2f, 3f, pen(ink, 2f))
            }
            AutoKind.MEET -> {
                for (x in -4..4 step 8) {
                    canvas.drawCircle(x.toFloat(), -3f, 2.5f, pen(ink))
                    canvas.drawRoundRect(x - 3f, 1f, x + 3f, 5f, 2f, 2f, pen(ink))
                }
            }
        }
        canvas.restore()
    }

    private fun tile(canvas: Canvas, camera: AutoMapCamera, at: TileAt, tile: MapTile) {
        val scale = (at.size / 4096).toFloat()
        canvas.save()
        canvas.translate(camera.xAt(at.origin).toFloat(), camera.yAt(at.origin).toFloat())
        canvas.rotate(-camera.heading.toFloat())
        canvas.scale(scale, scale)
        if (canvas.clipRect(0f, 0f, 4096f, 4096f)) {
            for ((ink, path) in tile.paths) {
                val width = ink.stroke * dp / scale
                if (ink >= TileInk.STREET) {
                    canvas.drawPath(path, pen(if (night) 0x11222e else 0xc3cbc5, width + 2 * dp / scale))
                }
                canvas.drawPath(path, pen(if (night) ink.night else ink.day, width))
            }
        }
        canvas.restore()
    }

    private fun route(canvas: Canvas, c: AutoMapCamera, line: AutoMapLine, progress: Double) {
        if (line.points.size < 2) return
        trace.rewind()
        done.rewind()
        val split = line.distances.last() * progress
        val wrap = round(c.focus.x - line.points.first().x)
        val bounds = RectF(-30f * dp, -30f * dp, canvas.width + 30f * dp, canvas.height + 30f * dp)
        var x = 0f
        var y = 0f
        var lift = true
        for ((i, raw) in line.points.withIndex()) {
            val p = if (wrap == 0.0) raw else World(raw.x + wrap, raw.y)
            val nx = c.xAt(p).toFloat()
            val ny = c.yAt(p).toFloat()
            if (i == 0 || max(x, nx) < bounds.left || min(x, nx) > bounds.right ||
                max(y, ny) < bounds.top || min(y, ny) > bounds.bottom) {
                lift = true
            } else {
                if (lift) {
                    trace.moveTo(x, y)
                    done.moveTo(x, y)
                    lift = false
                }
                labelGrid.add(x, y, nx, ny)
                trace.lineTo(nx, ny)
                val a = line.distances[i - 1]
                val b = line.distances[i]
                if (b <= split) done.lineTo(nx, ny) else if (a < split) {
                    val u = ((split - a) / (b - a)).toFloat()
                    done.lineTo(x + (nx - x) * u, y + (ny - y) * u)
                }
            }
            x = nx
            y = ny
        }
        canvas.drawPath(trace, pen(if (night) 0x07141c else Color.WHITE, 13 * dp))
        canvas.drawPath(trace, pen(if (night) 0x57f4cf else 0x006a61, 8 * dp))
        canvas.drawPath(done, pen(if (night) 0x58767c else 0x88a3a2, 8 * dp))
    }

    private fun labels(canvas: Canvas, area: MapWindow, c: AutoMapCamera, at: TileAt, tile: MapTile) {
        val step = at.size / c.scale / 4096
        for (label in tile.labels) {
            if (names.size >= 12) break
            if (label.name in names || label.rank == 6 && at.id.z < 12) continue
            val point = World(at.origin.x + label.x * step, at.origin.y + label.y * step)
            val x = c.xAt(point).toFloat()
            val y = c.yAt(point).toFloat()
            if (x < area.left || x > area.left + area.width || y < area.top || y > area.top + area.height) continue
            val size = (if (label.rank < 3) 18 else 14) * dp
            pen.textSize = size
            val half = pen.measureText(label.name) / 2 + 5 * dp
            if (half * 2 > area.width) continue
            val box = RectF()
            val gap = 8 * dp // route casing plus the label halo
            // Prefer the original anchor, then try the four adjacent positions.
            for (slot in 0..4) {
                val cx = when (slot) { 3 -> x + half + size; 4 -> x - half - size; else -> x }
                val cy = when (slot) { 1 -> y - 2 * size; 2 -> y + 2 * size; else -> y }
                box.set(cx - half, cy - size, cx + half, cy + size)
                if (box.left < area.left || box.right > area.left + area.width ||
                    box.top < area.top || box.bottom > area.top + area.height ||
                    labelGrid.intersects(box.left - gap, box.top - gap, box.right + gap, box.bottom + gap) ||
                    occupied.any { RectF.intersects(it, box) }) continue
                occupied.add(box)
                names.add(label.name)
                val baseline = cy + size * .34f
                canvas.drawText(label.name, cx, baseline, pen(if (night) 0x10252b else Color.WHITE, 3 * dp))
                canvas.drawText(label.name, cx, baseline, pen(if (night) 0xe9f9f4 else 0x344c50))
                break
            }
        }
    }

    private fun attribution(canvas: Canvas, area: RectF) {
        val credit = "OpenFreeMap · © OpenMapTiles · © OpenStreetMap"
        pen.textSize = 11 * dp
        pen.textSize *= min(1f, (area.width() - 8 * dp).coerceAtLeast(1f) / pen.measureText(credit))
        val x = area.centerX()
        val y = area.bottom - 4 * dp
        canvas.drawText(credit, x, y, pen(if (night) 0x122934 else Color.WHITE, 2 * dp))
        canvas.drawText(credit, x, y, pen(if (night) 0xf2f9f5 else 0x254244))
    }
}

/** Conservative 64×64 screen mask. Reuse 512 bytes instead of allocating a
 * rectangle per route segment or rescanning a long track for every name. */
internal class AutoLabelGrid {
    private val rows = LongArray(64)
    private lateinit var area: MapWindow

    fun reset(view: MapWindow) {
        area = view
        rows.fill(0L)
    }

    private fun row(y: Float) = floor((y - area.top) * 64 / area.height).toInt()
    private fun mask(left: Float, right: Float): Long {
        val from = ((left - area.left) * 64 / area.width).toInt().coerceIn(0, 63)
        val to = ((right - area.left) * 64 / area.width).toInt().coerceIn(0, 63)
        return (-1L shl from) and (-1L ushr (63 - to))
    }

    fun add(x: Float, y: Float, nx: Float, ny: Float) {
        if (max(x, nx) < area.left || min(x, nx) > area.left + area.width) return
        val first = max(0, row(min(y, ny)))
        val last = min(63, row(max(y, ny)))
        if (first > last) return
        if (first == last) {
            rows[first] = rows[first] or mask(min(x, nx), max(x, nx))
            return
        }
        // Only span the horizontal extent of the segment in each band.
        val slope = (nx - x) / (ny - y)
        var a = if (y < ny) x else nx
        for (r in first..last) {
            val b = if (r == last) {
                if (y < ny) nx else x
            } else x + (area.top + (r + 1) * area.height / 64f - y) * slope
            rows[r] = rows[r] or mask(min(a, b), max(a, b))
            a = b
        }
    }

    fun intersects(left: Float, top: Float, right: Float, bottom: Float): Boolean {
        val bits = mask(left, right)
        for (r in max(0, row(top))..min(63, row(bottom))) {
            if ((rows[r] and bits) != 0L) return true
        }
        return false
    }
}
