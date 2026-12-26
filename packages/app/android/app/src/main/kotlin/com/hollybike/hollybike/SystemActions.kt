package com.hollybike.hollybike

import android.app.Activity
import android.app.DownloadManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.CalendarContract
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar
import java.util.TimeZone

/** Delegate to Android without requesting calendar or broad storage permissions. */
internal class SystemActions(private val activity: Activity) {
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "com.hollybike/system").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "timeZone" -> return@setMethodCallHandler result.success(TimeZone.getDefault().id)
                    "localMinute" -> {
                        // Quiet hours use the account zone, including when travelling.
                        val zone = call.arguments as? String
                        if (zone == null || zone !in TimeZone.getAvailableIDs()) {
                            return@setMethodCallHandler result.error("invalid_zone", "Unknown time zone", null)
                        }
                        val now = Calendar.getInstance(TimeZone.getTimeZone(zone))
                        return@setMethodCallHandler result.success(now[Calendar.HOUR_OF_DAY] * 60 + now[Calendar.MINUTE])
                    }
                    "notificationSettings" -> {
                        notificationSettings(call.arguments as? String)
                        return@setMethodCallHandler result.success(true)
                    }
                    "calendar" -> calendar(call)
                    "download" -> download(call)
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            } catch (e: RuntimeException) {
                result.error("unavailable", "Android could not start this action", null)
            }
        }
    }

    private fun notificationSettings(channel: String?) {
        if (channel == GuideNotification.CHANNEL) GuideNotification.ensureChannel(activity)
        val intent = when {
            Build.VERSION.SDK_INT < 26 ->
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${activity.packageName}"))
            channel == null -> Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
            else -> Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
                .putExtra(Settings.EXTRA_CHANNEL_ID, channel)
        }
        activity.startActivity(intent)
    }

    private fun calendar(call: MethodCall) {
        val intent = Intent(Intent.ACTION_INSERT, CalendarContract.Events.CONTENT_URI).apply {
            putExtra(CalendarContract.Events.TITLE, call.argument<String>("title"))
            putExtra(CalendarContract.Events.DESCRIPTION, call.argument<String>("description"))
            putExtra(CalendarContract.Events.EVENT_LOCATION, call.argument<String>("location"))
            putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, requireNotNull(call.argument<Long>("start")))
            putExtra(CalendarContract.EXTRA_EVENT_END_TIME, requireNotNull(call.argument<Long>("end")))
        }
        activity.startActivity(intent)
    }

    private fun download(call: MethodCall) {
        val uri = Uri.parse(requireNotNull(call.argument<String>("url")))
        require(uri.scheme in setOf("https", "http") && !uri.host.isNullOrBlank())
        val name = requireNotNull(call.argument<String>("name")).replace('/', '_').replace('\\', '_')
        require(name.isNotBlank() && name != "." && name != "..")
        val request = DownloadManager.Request(uri).apply {
            call.argument<Map<String, String>>("headers")?.forEach { (key, value) ->
                addRequestHeader(key, value)
            }
            setTitle(name)
            setDescription("Téléchargement HollyBike")
            setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, name)
            } else {
                setDestinationInExternalFilesDir(activity, Environment.DIRECTORY_DOWNLOADS, name)
            }
        }
        activity.getSystemService(DownloadManager::class.java).enqueue(request)
    }
}
