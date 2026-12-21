package dev.failuremind.failuremind

import android.app.*
import android.app.job.*
import android.app.usage.*
import android.content.*
import android.os.Build

private fun allowed(c: Context): Boolean {
    val ops = c.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
    return ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, android.os.Process.myUid(),
        c.packageName) == AppOpsManager.MODE_ALLOWED
}

// Pair activity boundaries only when the same activity pauses. Ignore incomplete records.
private fun switches(c: Context, pkg: String, now: Long): List<Long> {
    val manager = c.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
    val events = manager.queryEvents(now - 86400000L, now) ?: error("Locked")
    val event = UsageEvents.Event()
    val starts = mutableMapOf<String, Long>()
    val short = mutableListOf<Long>()
    while (events.hasNextEvent()) {
        events.getNextEvent(event)
        if (event.packageName != pkg) continue
        val name = event.className ?: continue
        when (event.eventType) {
            UsageEvents.Event.MOVE_TO_FOREGROUND -> starts[name] = event.timeStamp
            UsageEvents.Event.MOVE_TO_BACKGROUND -> {
                val start = starts.remove(name) ?: continue
                if (event.timeStamp - start in 1L..5000L) short.add(event.timeStamp)
            }
        }
    }
    return short.distinct().sorted()
}

fun appReview(c: Context, pkg: String?): Map<String, Any?> {
    val now = System.currentTimeMillis()
    val apps = if (pkg == null) c.packageManager.queryIntentActivities(
        Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
        .associate { it.activityInfo.packageName to it.loadLabel(c.packageManager).toString() }
        else emptyMap()
    val exits = if (Build.VERSION.SDK_INT >= 30) runCatching {
        (c.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager)
            .getHistoricalProcessExitReasons(c.packageName, 0, 50).mapNotNull {
                val reason = when (it.reason) {
                    ApplicationExitInfo.REASON_CRASH -> "Crash"
                    ApplicationExitInfo.REASON_CRASH_NATIVE -> "Native crash"
                    ApplicationExitInfo.REASON_ANR -> "Not responding"
                    ApplicationExitInfo.REASON_LOW_MEMORY -> "Low memory exit"
                    else -> return@mapNotNull null
                }
                mapOf("time" to it.timestamp, "reason" to reason)
            }
    }.getOrNull() else null
    val access = allowed(c)
    val times = if (access && pkg != null) runCatching { switches(c,pkg,now) }.getOrNull() else null
    return mapOf("apps" to apps, "access" to access, "exits" to exits,
        "lastReview" to c.getSharedPreferences("review",0).getLong("lastReview",0),
        "times" to times, "watch" to c.getSharedPreferences("review",0).getString("watch",null))
}

private const val JOB = 84321
private const val FIRST = 84322
@Synchronized fun watchApp(c: Context, pkg: String?): Boolean {
    val scheduler = c.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
    val prefs = c.getSharedPreferences("review",0)
    if (pkg == null) {
        scheduler.cancel(JOB)
        scheduler.cancel(FIRST)
        prefs.edit().clear().apply()
        (c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(JOB)
        return true
    }
    if (!allowed(c)) return false
    val job = JobInfo.Builder(JOB,ComponentName(c,AppReviewJob::class.java))
        .setPeriodic(900000L).setPersisted(true).build()
    if (scheduler.schedule(job) != JobScheduler.RESULT_SUCCESS) return false
    // One early review while Android independently schedules recurring work.
    val initial = JobInfo.Builder(FIRST,ComponentName(c,AppReviewJob::class.java))
        .setMinimumLatency(60000L).setOverrideDeadline(180000L).build()
    runCatching { scheduler.schedule(initial) }
    prefs.edit().remove("lastReview").putString("watch",pkg).putLong("since",System.currentTimeMillis()).apply()
    return true
}

class AppReviewJob : JobService() {
    private val active = mutableMapOf<Int, JobParameters>()
    override fun onStartJob(params: JobParameters): Boolean {
        active[params.jobId] = params
        Thread {
            runCatching {
                val prefs = getSharedPreferences("review",0)
                val pkg = prefs.getString("watch",null) ?: return@runCatching
                if (!allowed(this)) return@runCatching
                val since = prefs.getLong("since",Long.MAX_VALUE)
                val times = switches(this,pkg,System.currentTimeMillis()).filter { it > since }
                android.os.Handler(mainLooper).post {
                    if (active[params.jobId] === params && prefs.getString("watch",null)==pkg &&
                        prefs.getLong("since",0L)==since) {
                        prefs.edit().putLong("lastReview", System.currentTimeMillis()).apply()
                    }
                }
                if (times.windowed(3).none { it.last() - it.first() <= 600000L }) return@runCatching
                val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
                if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(
                    NotificationChannel("reviews","App activity",NotificationManager.IMPORTANCE_DEFAULT))
                val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this,"reviews") else Notification.Builder(this)
                val tap = PendingIntent.getActivity(this,JOB,Intent(this,MainActivity::class.java),PendingIntent.FLAG_IMMUTABLE)
                val note = builder.setSmallIcon(android.R.drawable.ic_dialog_info)
                    .setContentTitle("Repeated short activity")
                    .setContentText("Open Apps to review. This can be normal switching.")
                    .setAutoCancel(true).setContentIntent(tap).build()
                android.os.Handler(mainLooper).post {
                    if (active[params.jobId] === params && prefs.getString("watch",null)==pkg &&
                        prefs.getLong("since",0L)==since && allowed(this)) {
                        if (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled()) return@post
                        if (Build.VERSION.SDK_INT >= 26 &&
                            manager.getNotificationChannel("reviews")?.importance == NotificationManager.IMPORTANCE_NONE) return@post
                        runCatching { manager.notify(JOB,note) }.onSuccess {
                            prefs.edit().putLong("since",times.last()).apply()
                        }
                    }
                }
            }
            android.os.Handler(mainLooper).post {
                if (active[params.jobId] === params) { active.remove(params.jobId); jobFinished(params,false) }
            }
        }.start()
        return true
    }
    override fun onStopJob(params: JobParameters): Boolean {
        if (active[params.jobId] === params) active.remove(params.jobId)
        return false
    }
}
