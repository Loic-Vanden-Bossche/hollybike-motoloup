package com.hollybike.hollybike

import android.app.KeyguardManager
import android.os.UserManager
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel

/**
 * Both Flutter engines run in this process. Plugin callbacks, including detach,
 * are dispatched on the Android main thread. Never block that thread waiting for Dart.
 */
class SessionStoreLock : FlutterPlugin {
	private companion object {
		var owner: SessionStoreLock? = null
		val queue = ArrayDeque<Pair<SessionStoreLock, MethodChannel.Result>>()
	}

	private lateinit var channel: MethodChannel

	override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
		channel = MethodChannel(binding.binaryMessenger, "com.hollybike/session_store")
		channel.setMethodCallHandler { call, result ->
			when (call.method) {
				"canRecover" -> {
					val context = binding.applicationContext
					result.success(
						owner === this &&
							context.getSystemService(UserManager::class.java)?.isUserUnlocked == true &&
							context.getSystemService(KeyguardManager::class.java)?.isDeviceLocked == false
					)
				}
				"acquire" -> {
					if (owner == null) {
						owner = this
						result.success(null)
					} else {
						queue.addLast(this to result)
					}
				}
				"release" -> {
					release()
					result.success(null)
				}
				else -> result.notImplemented()
			}
		}
	}

	private fun release() {
		if (owner !== this) return
		val next = queue.removeFirstOrNull()
		owner = next?.first
		next?.second?.success(null)
	}

	override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
		channel.setMethodCallHandler(null)
		queue.removeAll { it.first === this }
		release()
	}
}
