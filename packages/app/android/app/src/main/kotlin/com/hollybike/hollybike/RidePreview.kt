package com.hollybike.hollybike

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.Future
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import kotlin.math.max
import kotlin.math.roundToInt

internal data class RideCharts(
    val trace: Bitmap?,
    val elevation: Bitmap?,
    val altitude: String?,
)

/** One bounded, memory-only cache per owner. The service alone may publish. */
internal class RidePreview(private val onReady: () -> Unit) {
    private val worker = ThreadPoolExecutor(
        0, 1, 15, TimeUnit.SECONDS, ArrayBlockingQueue(1), ThreadPoolExecutor.DiscardOldestPolicy(),
    )
    private val main = Handler(Looper.getMainLooper())
    private var job: Future<*>? = null
    private var rows: List<*> = emptyList<Any>()
    private var revision: Any? = null
    private var requested: Request? = null
    private var charts: RideCharts? = null
    private var generatedAt = 0L
    private var generation = 0

    private data class Request(
        val rows: List<*>, val trace: Boolean, val elevation: Boolean,
        val night: Boolean, val progress: Int?, val width: Int,
    )

    fun update(frame: Map<*, *>) {
        frame["routeRevision"]?.let {
            if (it != revision) {
                reset()
                revision = it
            }
        }
        val raw = frame["preview"] as? List<*> ?: return
        if (raw.size !in 2..128) {
            reset()
            return
        }
        rows = raw.map { (it as? List<*>)?.take(3) }
    }

    fun reset() {
        generation++
        job?.cancel(true)
        job = null
        rows = emptyList<Any>()
        revision = null
        requested = null
        charts = null
        generatedAt = 0L
    }

    fun close() {
        reset()
        worker.shutdownNow()
        main.removeCallbacksAndMessages(null)
    }

    fun render(
        prefs: RidePreferences,
        night: Boolean,
        density: Float,
        progress: Int? = null,
    ): RideCharts? {
        if (worker.isShutdown || rows.isEmpty() || !prefs.trace && !prefs.elevation) return null
        val width = (if (prefs.trace && prefs.elevation) 130 else 250)
        val key = Request(
            rows, prefs.trace, prefs.elevation, night, progress,
            (width * density).roundToInt().coerceIn(144, 360),
        )
        val now = SystemClock.elapsedRealtime()
        val previous = requested
        if (previous == key) return charts
        if (previous != null && previous.night == night &&
            previous.trace == key.trace && previous.elevation == key.elevation && previous.width == key.width) {
            // A manoeuvre can update every second. Never redraw a chart at that cadence.
            if (now - generatedAt < 15_000L) return charts
        } else {
            charts = null
        }
        generatedAt = now
        requested = key
        job?.cancel(true)
        val version = ++generation
        job = worker.submit {
            val result = try {
                draw(key)
            } catch (_: RuntimeException) {
                null
            } catch (_: OutOfMemoryError) {
                null
            }
            if (!Thread.currentThread().isInterrupted) {
                main.post {
                    if (generation == version && charts != result) {
                        charts = result
                        onReady()
                    }
                }
            }
        }
        return charts
    }

    private fun draw(key: Request): RideCharts? {
        val points = ridePath(key.rows)
        if (points.isEmpty()) return null
        val primary = if (key.night) 0xff61f4d0.toInt() else 0xff006857.toInt()
        val accent = if (key.night) 0xffffb36f.toInt() else 0xff9f3200.toInt()
        val paper = if (key.night) 0xff112931.toInt() else 0xffe0ebea.toInt()
        val height = 120
        val width = key.width
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            strokeWidth = 5f
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        fun chart(paintChart: (Canvas) -> Unit): Bitmap {
            val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            paint.color = paper
            paint.style = Paint.Style.FILL
            canvas.drawRoundRect(0f, 0f, width.toFloat(), height.toFloat(), 18f, 18f, paint)
            paint.style = Paint.Style.STROKE
            paintChart(canvas)
            return bitmap
        }
        val pixels = projectRide(points, width, height)
        val trace = if (!key.trace || pixels.isEmpty()) null else chart { canvas ->
            val done = points.last().distance * (key.progress ?: ROUTE_MAX) / ROUTE_MAX
            var head = pixels.first()
            for (i in 1 until pixels.size) {
                val a = pixels[i - 1]
                val b = pixels[i]
                if (b.start) continue
                paint.color = primary
                if (points[i].distance <= done) {
                    canvas.drawLine(a.x, a.y, b.x, b.y, paint)
                    head = b
                } else {
                    val previous = points[i - 1].distance
                    var start = a
                    if (done > previous) {
                        val t = ((done - previous) / (points[i].distance - previous)).toFloat()
                        head = RidePixel(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, false)
                        canvas.drawLine(a.x, a.y, head.x, head.y, paint)
                        start = head
                    }
                    paint.alpha = 100
                    canvas.drawLine(start.x, start.y, b.x, b.y, paint)
                }
            }
            paint.style = Paint.Style.FILL
            paint.color = paper
            canvas.drawCircle(head.x, head.y, 11f, paint)
            paint.color = accent
            canvas.drawCircle(head.x, head.y, 8f, paint)
        }
        val samples = points.mapNotNull { it.height }
        val low = samples.minOrNull()
        val high = samples.maxOrNull()
        var caption: String? = null
        val elevation = if (!key.elevation || low == null || high == null ||
            points.zipWithNext().none { (a, b) ->
                !b.start && a.height != null && b.height != null && b.distance > a.distance
            }) null else chart { canvas ->
            val range = max(50.0, high - low)
            val mid = (high + low) / 2
            val path = Path()
            var start = true
            for (p in points) {
                if (p.height == null) {
                    start = true
                    continue
                }
                val x = (12 + p.distance / points.last().distance * (width - 24)).toFloat()
                val y = (height / 2 - (p.height - mid) / range * (height - 24)).toFloat()
                if (start || p.start) path.moveTo(x, y) else path.lineTo(x, y)
                start = false
            }
            paint.color = accent
            canvas.drawPath(path, paint)
            caption = if (low.roundToInt() == high.roundToInt()) "${low.roundToInt()} m"
                else "${low.roundToInt()}–${high.roundToInt()} m"
        }
        return if (trace == null && elevation == null) null else RideCharts(trace, elevation, caption)
    }
}
