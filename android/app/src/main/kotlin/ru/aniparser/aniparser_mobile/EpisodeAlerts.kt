package ru.aniparser.aniparser_mobile

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.SystemClock
import org.json.JSONObject
import java.util.concurrent.Executors

internal object EpisodeAlerts {
    const val CHANNEL = "episodes"
    private const val JOB = 733
    private val worker = Executors.newSingleThreadExecutor()
    private val commands = Executors.newSingleThreadExecutor()
    private fun manager(app: Context) = app.getSystemService(NotificationManager::class.java)

    fun enabled(app: Context): Boolean {
        val service = manager(app)
        service.createNotificationChannel(NotificationChannel(
            CHANNEL, "Новые серии", NotificationManager.IMPORTANCE_DEFAULT))
        return service.areNotificationsEnabled() &&
            service.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
    }

    private fun request(method: String, data: JSONObject = JSONObject()): JSONObject {
        val reply = CoreService.session().request(data.put("method", method), 35_000)
        check(reply.optBoolean("ok")) { reply.optString("error") }
        return reply
    }

    @Synchronized
    private fun migrate(app: Context) {
        val legacy = app.getSharedPreferences(CHANNEL, 0)
        migrateAlertRules(legacy.all,
            importRule = { request("importEpisodeAlerts", JSONObject().put("rule", it)) },
            committed = { key -> legacy.edit().remove(key).apply() },
            quarantine = { key, raw ->
                legacy.edit().putString("invalid:$key", raw).remove(key).apply()
            })
        if (legacy.contains("cursor")) legacy.edit().remove("cursor").apply()
    }

    fun configure(app: Context, data: JSONObject? = null,
                  done: (Result<List<String>>) -> Unit = {}) {
        commands.execute {
            done(runCatching {
                migrate(app)
                val response = if (data == null) request("listEpisodeAlerts")
                    else request("setEpisodeAlert", JSONObject().put("rule", data))
                val alerts = response.getJSONArray("alerts")
                val scheduler = app.getSystemService(JobScheduler::class.java)
                if (alerts.length() == 0) scheduler.cancel(JOB)
                else if (scheduler.getPendingJob(JOB) == null) {
                    val job = JobInfo.Builder(JOB, ComponentName(app, EpisodeAlertJob::class.java))
                        .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                        .setPeriodic(15 * 60_000L).setPersisted(true).build()
                    check(scheduler.schedule(job) == JobScheduler.RESULT_SUCCESS)
                }
                if (data != null) manager(app).cancel(data.getLong("id").toString(), JOB)
                (0 until alerts.length()).map { alerts.getJSONObject(it).toString() }
            })
        }
    }

    fun refresh(app: Context, active: () -> Boolean, done: () -> Unit) {
        worker.execute {
            try {
                migrate(app)
                val deadline = SystemClock.elapsedRealtime() + 180_000
                val alerts = request("listEpisodeAlerts").getJSONArray("alerts")
                for (i in 0 until alerts.length()) {
                    if (!active() || SystemClock.elapsedRealtime() >= deadline || !enabled(app) ||
                        app.getSharedPreferences("offline_mode", 0).getBoolean("manual", false)) break
                    val rule = alerts.getJSONObject(i)
                    val id = rule.getLong("id")
                    try {
                        val alert = request("checkEpisodeAlert", JSONObject().put("anime_id", id))
                            .optJSONObject("alert") ?: continue
                        if (!active() || !enabled(app) || rule.getLong("seq") != alert.getLong("seq")) continue
                        notify(app, id.toString(), alert)
                        request("ackEpisodeAlert", JSONObject().put("anime_id", id)
                            .put("seq", alert.getLong("seq")).put("time", alert.getLong("time")))
                    } catch (_: Exception) {
                        // Core retains unacknowledged events for the next job.
                    }
                }
            } catch (_: Exception) {
                // Retry when Core becomes available again.
            } finally {
                done()
            }
        }
    }

    private fun notify(app: Context, key: String, rule: JSONObject) {
        val text = rule.getString("text")
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("app://aniparser/anime/$key"),
            app, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val notification = Notification.Builder(app, CHANNEL)
            .setSmallIcon(R.drawable.ic_friend_notification)
            .setContentTitle(rule.getString("title")).setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setAutoCancel(true).setVisibility(Notification.VISIBILITY_PRIVATE)
            .setContentIntent(PendingIntent.getActivity(app, JOB, intent, PendingIntent.FLAG_IMMUTABLE))
            .build()
        manager(app).notify(key, JOB, notification)
    }
}

class EpisodeAlertJob : CoreAlertJob() {
    override val jobTimeout = 220_000L
    override fun enabled() = EpisodeAlerts.enabled(this)
    override fun refresh(done: () -> Unit) =
        EpisodeAlerts.refresh(applicationContext, { running }, done)
}
