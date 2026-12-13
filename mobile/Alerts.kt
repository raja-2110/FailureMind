package dev.failuremind.failuremind

import android.app.*
import android.os.Build
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private fun enabled(): Boolean {
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel("incidents", "Service incidents", NotificationManager.IMPORTANCE_DEFAULT))
            if (manager.getNotificationChannel("incidents").importance == 0) return false
        }
        return Build.VERSION.SDK_INT < 24 || manager.areNotificationsEnabled()
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "failuremind/alerts").setMethodCallHandler { call, result ->
            when (call.method) {
                "enable" -> {
                    if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED) {
                        if (pending != null) result.success(false)
                        else {
                            pending = result
                            requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 301)
                        }
                    } else result.success(enabled())
                }
                "show" -> {
                    if (enabled()) {
                        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "incidents") else Notification.Builder(this)
                        val tap = PendingIntent.getActivity(this, 0, android.content.Intent(this, MainActivity::class.java).addFlags(android.content.Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
                        val notification = builder.setSmallIcon(android.R.drawable.ic_dialog_info)
                            .setContentTitle(call.argument<String>("host"))
                            .setContentText(call.argument<String>("message")).setContentIntent(tap).setAutoCancel(true).build()
                        (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).notify(call.argument<Int>("id") ?: 1, notification)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == 301) {
            pending?.success(enabled())
            pending = null
        }
    }
}
