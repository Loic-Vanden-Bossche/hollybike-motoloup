package com.hollybike.hollybike.auto

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.location.Geocoder
import android.location.Location
import android.location.LocationManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.core.location.LocationManagerCompat
import java.util.concurrent.SynchronousQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

private val geoPool = ThreadPoolExecutor(0, 2, 15, TimeUnit.SECONDS, SynchronousQueue())

/** Only explicit submissions use the device geocoder. Never send partial keystrokes or a track. */
@Suppress("DEPRECATION")
internal fun resolveAutoQuery(context: Context, query: AutoQuery, callback: (AutoMatches) -> Unit) {
    query.point?.let { return callback(AutoMatches(listOf(AutoPlace(query.text, it)))) }
    val unavailable = AutoMatches(error = AddressError.UNAVAILABLE)
    if (!runCatching { Geocoder.isPresent() }.getOrDefault(false)) return callback(unavailable)
    val main = Handler(Looper.getMainLooper())
    var pending = true
    val timeout = Runnable { pending = false; callback(AutoMatches(error = AddressError.TIMEOUT)) }
    main.postDelayed(timeout, 10000)
    val app = context.applicationContext
    try {
        geoPool.execute {
            val places = runCatching {
                Geocoder(app).getFromLocationName(query.text, 5)?.mapNotNull { address ->
                    if (!address.hasLatitude() || !address.hasLongitude()) return@mapNotNull null
                    val point = AutoPoint.read(address.latitude, address.longitude) ?: return@mapNotNull null
                    AutoPlace((address.getAddressLine(0) ?: query.text).take(100), point)
                }?.distinctBy { it.point }
            }.getOrNull()
            main.post {
                if (pending) {
                    pending = false
                    main.removeCallbacks(timeout)
                    callback(if (places == null) unavailable else AutoMatches(places))
                }
            }
        }
    } catch (_: RuntimeException) {
        main.removeCallbacks(timeout)
        pending = false
        callback(unavailable)
    }
}

internal fun Location.reliable(): AutoPoint? {
    if (!hasAccuracy() || accuracy !in 0f..40f ||
        (SystemClock.elapsedRealtimeNanos() - elapsedRealtimeNanos) !in 0L..10000000000L) return null
    return AutoPoint.read(latitude, longitude)
}

internal fun Context.hasPreciseGps() =
    checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

/** One location listener only while the free map is visible or a route is being prepared. */
internal class AutoGps(private val context: Context) {
    private val source get() = context.getSystemService(LocationManager::class.java)
    private var listener: androidx.core.location.LocationListenerCompat? = null

    @SuppressLint("MissingPermission")
    fun start(update: (Location) -> Unit): Boolean {
        close()
        if (!context.hasPreciseGps()) return false
        val gps = source ?: return false
        return runCatching {
            val provider = LocationManager.GPS_PROVIDER
            if (!gps.isProviderEnabled(provider)) return false
            val callback = object : androidx.core.location.LocationListenerCompat {
                override fun onLocationChanged(location: Location) {
                    if (listener === this && location.reliable() != null) update(location)
                }
            }
            listener = callback
            LocationManagerCompat.requestLocationUpdates(gps, provider,
                androidx.core.location.LocationRequestCompat.Builder(1000L).build(),
                callback, Looper.getMainLooper())
            gps.getLastKnownLocation(provider)?.takeIf { it.reliable() != null }?.let(update)
            true
        }.getOrElse { close(); false }
    }

    fun close() {
        val previous = listener ?: return
        listener = null
        try {
            source?.removeUpdates(previous)
        } catch (_: SecurityException) {
            // Location permission was revoked during the session.
        }
    }
}
