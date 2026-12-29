@file:Suppress("DEPRECATION")

package com.hollybike.hollybike

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.*
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

/** Scan only on an explicit action. Each client owns its scan, links and
 * retry queue. Never bond a device or connect to a discovery on its own. */
@SuppressLint("MissingPermission")
internal class CycleSensors(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "com.hollybike/cycle_sensors")
    private val main = Handler(Looper.getMainLooper())
    private val adapter get() = activity.getSystemService(BluetoothManager::class.java)?.adapter
    private val links = mutableMapOf<String, Link>()
    private var scan: ScanCallback? = null
    private fun uuid(id: Int) = UUID.fromString("0000${id.toString(16)}-0000-1000-8000-00805f9b34fb")
    private val services = mapOf(0x1816 to 0x2a5b, 0x1818 to 0x2a63, 0x180d to 0x2a37, 0x1826 to 0x2ad2)
    private fun granted(permission: String) = activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun authorized(scan: Boolean): Boolean {
        if (Build.VERSION.SDK_INT < 31) return !scan || granted(Manifest.permission.ACCESS_FINE_LOCATION)
        return granted(Manifest.permission.BLUETOOTH_CONNECT) && (!scan || granted(Manifest.permission.BLUETOOTH_SCAN))
    }

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "legacy" -> result.success(Build.VERSION.SDK_INT < 31)
                    "scan" -> {
                        check(authorized(true))
                        search()
                        result.success(null)
                    }
                    "stopScan" -> {
                        stopScan()
                        result.success(null)
                    }
                    "connect" -> {
                        check(authorized(false))
                        val id = requireNotNull(call.argument<String>("id"))
                        val mm = requireNotNull(call.argument<Int>("wheel"))
                        require(mm in 500..3500 && BluetoothAdapter.checkBluetoothAddress(id))
                        links.remove(id)?.release()
                        require(links.size < 8)
                        val link = Link(id, mm)
                        links[id] = link
                        link.start()
                        result.success(null)
                    }
                    "disconnect" -> {
                        links.remove(call.arguments as String)?.release()
                        result.success(null)
                    }
                    "close" -> {
                        close()
                        result.success(null)
                    }
                    "pulse" -> {
                        val vibrator = activity.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
                        if (Build.VERSION.SDK_INT >= 26) vibrator.vibrate(VibrationEffect.createOneShot(170, VibrationEffect.DEFAULT_AMPLITUDE))
                        else vibrator.vibrate(170)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: RuntimeException) {
                result.error("unavailable", "Vérifiez le Bluetooth et les autorisations.", null)
            }
        }
    }

    private fun stopScan() {
        val active = scan ?: return
        scan = null
        try {
            adapter?.bluetoothLeScanner?.stopScan(active)
        } catch (_: RuntimeException) {
            // Bluetooth may already be switched off.
        }
    }

    fun close() {
        stopScan()
        links.values.forEach { it.release() }
        links.clear()
        main.removeCallbacksAndMessages(null)
    }

    private fun search() {
        stopScan()
        val scanner = checkNotNull(adapter?.bluetoothLeScanner)
        val callback = object : ScanCallback() {
            override fun onScanResult(callbackType: Int, result: ScanResult) {
                if (scan !== this || !authorized(true)) return
                val advertised = result.scanRecord?.serviceUuids.orEmpty()
                val types = services.keys.filter { service -> advertised.any { it.uuid == uuid(service) } }
                if (types.isEmpty()) return
                channel.invokeMethod("found", mapOf(
                    "id" to result.device.address,
                    "name" to result.scanRecord?.deviceName?.take(64),
                    "types" to types,
                ))
            }

            override fun onScanFailed(errorCode: Int) {
                if (scan !== this) return
                scan = null
                channel.invokeMethod("failed", null)
            }
        }
        scan = callback
        scanner.startScan(callback)
        main.postDelayed({ if (scan === callback) stopScan() }, 12000)
    }

    private inner class Link(val id: String, val wheel: Int) : BluetoothGattCallback() {
        private var gatt: BluetoothGatt? = null
        private val waiting = ArrayDeque<BluetoothGattCharacteristic>()
        private var decoder = CycleMeasurement(wheel)
        private var ready = false
        private val reconnect = Runnable { start() }
        private val timeout = Runnable { if (!ready && links[id] === this) lost() }

        fun start() {
            if (links[id] !== this) return
            channel.invokeMethod("link", mapOf("id" to id, "state" to "pending"))
            try {
                check(authorized(false))
                val device = checkNotNull(adapter?.getRemoteDevice(id))
                gatt = checkNotNull(device.connectGatt(activity, false, this, BluetoothDevice.TRANSPORT_LE))
                main.postDelayed(timeout, 18000)
            } catch (_: RuntimeException) {
                lost()
            }
        }

        fun release() {
            val client = gatt
            gatt = null
            ready = false
            waiting.clear()
            decoder = CycleMeasurement(wheel)
            main.removeCallbacks(timeout)
            main.removeCallbacks(reconnect)
            try {
                client?.close()
            } catch (_: RuntimeException) {
                // Permission can be revoked while connected.
            }
        }

        private fun lost() {
            release()
            channel.invokeMethod("link", mapOf("id" to id, "state" to "lost"))
            if (authorized(false)) main.postDelayed(reconnect, 7000)
        }

        private fun consume(client: BluetoothGatt, op: () -> Unit) {
            main.post {
                if (links[id] !== this || gatt !== client) return@post
                try { op() } catch (_: RuntimeException) { lost() }
            }
        }

        override fun onConnectionStateChange(client: BluetoothGatt, status: Int, newState: Int) {
            consume(client) {
                if (status != BluetoothGatt.GATT_SUCCESS || newState == BluetoothProfile.STATE_DISCONNECTED) lost()
                else if (newState == BluetoothProfile.STATE_CONNECTED && !client.discoverServices()) lost()
            }
        }

        override fun onServicesDiscovered(client: BluetoothGatt, status: Int) {
            consume(client) {
                if (status != BluetoothGatt.GATT_SUCCESS) {
                    lost()
                    return@consume
                }
                for ((service, measurement) in services) {
                    client.getService(uuid(service))?.getCharacteristic(uuid(measurement))?.let { waiting.addLast(it) }
                }
                subscribe(client)
            }
        }

        // GATT accepts one descriptor write or battery read at a time.
        private fun subscribe(client: BluetoothGatt) {
            while (waiting.isNotEmpty()) {
                val value = waiting.removeFirst()
                val descriptor = value.getDescriptor(uuid(0x2902)) ?: continue
                if (!client.setCharacteristicNotification(value, true)) continue
                val enable = if (value.properties and BluetoothGattCharacteristic.PROPERTY_NOTIFY != 0)
                    BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                else BluetoothGattDescriptor.ENABLE_INDICATION_VALUE
                val sent = if (Build.VERSION.SDK_INT >= 33)
                    client.writeDescriptor(descriptor, enable) == BluetoothStatusCodes.SUCCESS
                else {
                    descriptor.value = enable
                    client.writeDescriptor(descriptor)
                }
                if (sent) return
            }
            if (!ready) {
                lost()
                return
            }
            channel.invokeMethod("link", mapOf("id" to id, "state" to "ready"))
            client.getService(uuid(0x180f))?.getCharacteristic(uuid(0x2a19))?.let { client.readCharacteristic(it) }
        }

        override fun onDescriptorWrite(client: BluetoothGatt, descriptor: BluetoothGattDescriptor, status: Int) {
            consume(client) {
                if (status == BluetoothGatt.GATT_SUCCESS) ready = true
                subscribe(client)
            }
        }

        private fun update(client: BluetoothGatt, characteristic: BluetoothGattCharacteristic, data: ByteArray) {
            consume(client) {
                val code = ((characteristic.uuid.mostSignificantBits ushr 32) and 65535).toInt()
                val values = decoder.read(code, data)
                if (values.isNotEmpty()) channel.invokeMethod("sample", values + mapOf("id" to id))
            }
        }

        override fun onCharacteristicChanged(client: BluetoothGatt, characteristic: BluetoothGattCharacteristic, value: ByteArray) =
            update(client, characteristic, value)

        @Deprecated("Compatibility below API 33")
        override fun onCharacteristicChanged(client: BluetoothGatt, characteristic: BluetoothGattCharacteristic) {
            characteristic.value?.copyOf()?.let { update(client, characteristic, it) }
        }

        override fun onCharacteristicRead(client: BluetoothGatt, characteristic: BluetoothGattCharacteristic, value: ByteArray, status: Int) {
            if (status == BluetoothGatt.GATT_SUCCESS) update(client, characteristic, value)
        }

        @Deprecated("Compatibility below API 33")
        override fun onCharacteristicRead(client: BluetoothGatt, characteristic: BluetoothGattCharacteristic, status: Int) {
            if (status == BluetoothGatt.GATT_SUCCESS) characteristic.value?.copyOf()?.let { update(client, characteristic, it) }
        }
    }
}
