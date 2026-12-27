package com.hollybike.hollybike.auto

import android.graphics.Rect
import android.os.Handler
import android.os.HandlerThread
import android.view.Surface
import androidx.car.app.CarContext
import androidx.car.app.SurfaceCallback
import androidx.car.app.SurfaceContainer

/** All surface, camera and tile mutations run on one rendering thread. Host
 * callbacks never wait for the Surface lock, disk, network or path decoding. */
internal class AutoMap(context: CarContext) : SurfaceCallback {
    private val worker = HandlerThread("HollyBike-map").apply { start() }
    private val handler = Handler(worker.looper)
    private val tiles = AutoMapTiles(handler) { invalidate() }
    private val paint = AutoMapPainter()
    private var surface: Surface? = null
    private var density = 1f
    private var stable = Rect()
    private var visible = Rect()
    private var dark = context.isDarkMode
    private var ride: AutoRide? = null
    private var line = AutoMapLine(emptyList())
    private var camera: AutoMapCamera? = null
    private var manual: AutoMapCamera? = null
    private var overview = false
    private var queued = false
    @Volatile private var closed = false

    override fun onSurfaceAvailable(surfaceContainer: SurfaceContainer) {
        val next = surfaceContainer.surface
        if (closed) {
            next?.release()
            return
        }
        handler.post {
            if (surface !== next) surface?.release()
            surface = next
            density = (surfaceContainer.dpi / 160f).coerceIn(1f, 4f)
            visible.setEmpty()
            stable.setEmpty()
            follow()
        }
    }

    override fun onSurfaceDestroyed(surfaceContainer: SurfaceContainer) {
        val old = surfaceContainer.surface
        if (closed) {
            old?.release()
            return
        }
        handler.post {
            if (old !== surface) old?.release()
            surface?.release()
            surface = null
            tiles.pause()
        }
    }

    override fun onStableAreaChanged(stableArea: Rect) {
        val value = Rect(stableArea)
        handler.post { stable = value; invalidate() }
    }

    override fun onVisibleAreaChanged(visibleArea: Rect) {
        val value = Rect(visibleArea)
        handler.post { visible = value; invalidate() }
    }

    fun update(data: AutoRide?, dark: Boolean) {
        handler.post {
            if (data?.id != ride?.id || data?.guided != ride?.guided || data?.privateMode != ride?.privateMode ||
                data?.online != ride?.online || data?.offline !== ride?.offline) {
                follow()
                tiles.pause(clear = true)
            }
            if (data?.preview != ride?.preview) {
                if (data?.preview == null) follow() else {
                    manual = null
                    overview = true
                    temporary()
                }
            }
            this.dark = dark
            ride = data
            if (data == null || data.privateMode || !data.online && data.offline == null) tiles.pause(clear = true)
            val path = data?.route.orEmpty()
            if (line.source !== path) line = AutoMapLine(path)
            invalidate()
        }
    }

    private fun browse(move: (AutoMapCamera) -> AutoMapCamera) {
        handler.post {
            manual = move(manual ?: camera ?: return@post)
            temporary()
        }
    }

    override fun onScroll(distanceX: Float, distanceY: Float) {
        if (distanceX in -16384f..16384f && distanceY in -16384f..16384f) {
            browse { it.pan(distanceX.toDouble(), distanceY.toDouble()) }
        }
    }

    override fun onScale(focusX: Float, focusY: Float, scaleFactor: Float) {
        if (!scaleFactor.isFinite() || scaleFactor <= 0) return
        browse {
            if (focusX in 0f..16384f && focusY in 0f..16384f) {
                it.zoom(scaleFactor.toDouble(), focusX.toDouble(), focusY.toDouble())
            } else it.zoom(scaleFactor.toDouble())
        }
    }

    fun zoom(delta: Int) = browse { it.zoom(if (delta > 0) 1.65 else 1 / 1.65) }

    fun overview() {
        handler.post {
            manual = null
            overview = true
            temporary()
        }
    }

    fun recenter() {
        handler.post { follow() }
    }

    private val autoReturn = Runnable { follow() }

    private fun temporary() {
        handler.removeCallbacks(autoReturn)
        handler.postDelayed(autoReturn, 12_000)
        invalidate()
    }

    private fun follow() {
        handler.removeCallbacks(autoReturn)
        manual = null
        camera = null
        overview = false
        invalidate()
    }

    private fun invalidate() {
        if (queued || closed || surface == null) return
        queued = true
        handler.postDelayed({
            queued = false
            if (!closed) render()
        }, 32)
    }

    private fun render() {
        val target = surface?.takeIf { it.isValid } ?: return
        try {
            val canvas = target.lockCanvas(null)
            try {
                val area = Rect(0, 0, canvas.width, canvas.height)
                if (!visible.isEmpty) area.intersect(visible)
                if (!stable.isEmpty) area.intersect(stable)
                val view = MapWindow(area.left, area.top, area.width(), area.height())
                val data = ride
                val position = data?.position
                camera = manual ?: if (position == null || overview) {
                    val points = line.points.toMutableList()
                    listOfNotNull(position, data?.destination, data?.preview).forEach {
                        val p = World.from(it)
                        points.add(points.firstOrNull()?.let(p::near) ?: p)
                    }
                    AutoMapCamera.fit(points, view)
                } else AutoMapCamera.follow(position, view, data.bearing, data.speed)
                paint.draw(canvas, density, dark, view, camera, line, data, tiles)
            } finally {
                target.unlockCanvasAndPost(canvas)
            }
        } catch (_: Surface.OutOfResourcesException) {
            // Retry on the next host or GPS change.
        } catch (_: RuntimeException) {
            // The host can disconnect while drawing. Guidance remains independent.
        }
    }

    fun close() {
        if (closed) return
        closed = true
        handler.post {
            handler.removeCallbacks(autoReturn)
            tiles.close()
            surface?.release()
            surface = null
            ride = null
            line = AutoMapLine(emptyList())
            worker.quitSafely()
        }
    }
}
