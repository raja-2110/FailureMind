package dev.failuremind.failuremind

import android.app.*
import android.os.Build
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var document: Pair<MethodChannel.Result, ByteArray>? = null

    @Deprecated("Activity result compatibility")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        if (requestCode != 604) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val (reply, bytes) = document ?: return
        document = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            reply.success(false)
            return
        }
        Thread {
            val saved = runCatching {
                requireNotNull(contentResolver.openOutputStream(uri, "wt")).use { it.write(bytes) }
            }.isSuccess
            runOnUiThread {
                if (saved) reply.success(true) else reply.error("write","Could not save PDF",null)
            }
        }.start()
    }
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
                "exportPdf" -> {
                    val bytes = call.arguments as? ByteArray
                    if (bytes == null || document != null) result.error("busy","Export unavailable",null)
                    else {
                        document = Pair(result,bytes)
                        val intent = android.content.Intent(android.content.Intent.ACTION_CREATE_DOCUMENT)
                            .addCategory(android.content.Intent.CATEGORY_OPENABLE)
                            .setType("application/pdf")
                            .putExtra(android.content.Intent.EXTRA_TITLE,"FailureMind-report.pdf")
                        try { startActivityForResult(intent,604) }
                        catch (_: Exception) { document = null; result.error("picker","No document picker",null) }
                    }
                }
                "schedule" -> {
                    val urls = call.argument<List<String>>("urls").orEmpty().toSet()
                    val scheduler = getSystemService(JOB_SCHEDULER_SERVICE) as android.app.job.JobScheduler
                    val store = getSharedPreferences("monitor", MODE_PRIVATE)
                    try {
                        synchronized(MonitorJob.lock) {
                            store.edit().putStringSet("urls",urls).putBoolean("alerts",call.argument<Boolean>("alerts")==true).commit()
                        }
                        if (urls.isEmpty()) {
                            scheduler.cancel(MonitorJob.ID)
                            result.success(true)
                        } else {
                            val job = android.app.job.JobInfo.Builder(MonitorJob.ID,android.content.ComponentName(this,MonitorJob::class.java))
                                .setRequiredNetworkType(android.app.job.JobInfo.NETWORK_TYPE_ANY)
                                .setPeriodic(15*60*1000L).setPersisted(true).build()
                            result.success(scheduler.schedule(job)==android.app.job.JobScheduler.RESULT_SUCCESS)
                        }
                    } catch (_: Exception) { result.success(false) }
                }
                "collect" -> synchronized(MonitorJob.lock) {
                    val store = getSharedPreferences("monitor", MODE_PRIVATE)
                    val data = store.getString("queue","[]")
                    store.edit().remove("queue").apply()
                    result.success(data)
                }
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

// Only public health URLs are scheduled. Viewer tokens never reach the job.
class MonitorJob : android.app.job.JobService() {
    companion object {
        const val ID = 407
        val lock = Any()
    }
    @Volatile private var stopped = false
    override fun onStopJob(params: android.app.job.JobParameters): Boolean {
        stopped = true
        return false
    }
    override fun onStartJob(params: android.app.job.JobParameters): Boolean {
        stopped = false
        val store = getSharedPreferences("monitor", MODE_PRIVATE)
        val urls = store.getStringSet("urls", emptySet())?.toList().orEmpty()
        Thread {
            for (url in urls) {
                if (stopped || !store.getStringSet("urls", emptySet())!!.contains(url)) break
                val start = android.os.SystemClock.elapsedRealtime()
                val code = try {
                    val c = java.net.URL(url).openConnection() as javax.net.ssl.HttpsURLConnection
                    try {
                        c.connectTimeout = 4000
                        c.readTimeout = 4000
                        c.instanceFollowRedirects = false
                        c.useCaches = false
                        c.responseCode
                    } finally { c.disconnect() }
                } catch (_: Exception) { 0 }
                val ms = android.os.SystemClock.elapsedRealtime() - start
                synchronized(lock) {
                    if (!stopped && store.getStringSet("urls", emptySet())!!.contains(url)) {
                        val q = org.json.JSONArray(store.getString("queue","[]"))
                        q.put(org.json.JSONArray().put(url).put(code).put(ms).put(System.currentTimeMillis()))
                        while (q.length() > 160) q.remove(0)
                        store.edit().putString("queue",q.toString()).apply()
                        if (store.getBoolean("alerts",false) && (code !in 200..399 || ms >= 1500)) {
                            try {
                                val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this,"incidents") else Notification.Builder(this)
                                val tap = PendingIntent.getActivity(this, 0, android.content.Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
                                val n = b.setSmallIcon(android.R.drawable.ic_dialog_info).setContentTitle(java.net.URL(url).host)
                                    .setContentText("Background check failed • ${ms}ms").setContentIntent(tap).setAutoCancel(true).build()
                                (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).notify(url.hashCode(),n)
                            } catch (_: Exception) { /* permission may have been revoked */ }
                        }
                    }
                }
            }
            if (!stopped) jobFinished(params,false)
        }.start()
        return true
    }
}
