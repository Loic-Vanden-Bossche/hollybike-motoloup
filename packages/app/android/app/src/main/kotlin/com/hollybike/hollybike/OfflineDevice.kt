package com.hollybike.hollybike

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.PowerManager
import android.os.StatFs
import android.os.SystemClock
import com.hollybike.hollybike.tracking.TrackingForegroundService
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

internal fun Context.registerOfflineDevice(messenger: BinaryMessenger) {
    MethodChannel(messenger, "com.hollybike/offline_device").setMethodCallHandler { call, result ->
        when (call.method) {
            "space" -> result.success(StatFs(filesDir.path).availableBytes)
            "sample" -> {
                val battery = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
                val level = battery?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
                val scale = battery?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
                val manager = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
                val power = getSystemService(Context.POWER_SERVICE) as PowerManager
                val service = TrackingForegroundService.current
                result.success(mapOf(
                    "busy" to (service?.guideId != null || service?.recordingActive == true),
                    "percent" to if (scale > 0 && level in 0..scale) level * 100.0 / scale else null,
                    "charge" to manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CHARGE_COUNTER).takeIf { it > 0 },
                    "plugged" to (battery?.getIntExtra(BatteryManager.EXTRA_PLUGGED, -1) != 0),
                    "dark" to !power.isInteractive,
                    "elapsed" to SystemClock.elapsedRealtime()
                ))
            }
            else -> result.notImplemented()
        }
    }
}
