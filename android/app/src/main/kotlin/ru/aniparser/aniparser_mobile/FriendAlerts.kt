package ru.aniparser.aniparser_mobile

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.net.LocalSocket
import android.net.LocalSocketAddress
import android.net.Uri
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.SystemClock
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import java.security.MessageDigest
import org.json.JSONObject
import java.util.concurrent.Executors

// The activity and JobService share a single writer in the application process.
// Only Core owns credentials and talks to the server.
internal object FriendAlerts {
    private const val CHANNEL = "friends"
    private const val ID = 731
    private val worker = Executors.newSingleThreadExecutor()
    private var lastCheck = 0L
    private var lastCount = -1

    fun enabled(context: Context): Boolean {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(CHANNEL) == null) {
            manager.createNotificationChannel(NotificationChannel(
                CHANNEL, "Друзья", NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Заявки в друзья, рекомендации аниме и благодарности"
            })
        }
        return manager.areNotificationsEnabled() &&
            manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
    }

    fun configure(context: Context, signedIn: Boolean) {
        val scheduler = context.getSystemService(JobScheduler::class.java)
        if (!signedIn || !enabled(context)) {
            if (scheduler.getPendingJob(ID) != null) scheduler.cancel(ID)
            scheduler.cancel(732)
            worker.execute {
                context.getSystemService(NotificationManager::class.java).cancel(ID)
                lastCount = -1
                val prefs = context.getSharedPreferences(CHANNEL, 0)
                if (signedIn && prefs.contains("registration") &&
                    !context.getSharedPreferences("offline_mode", 0).getBoolean("manual", false)) {
                    runCatching { request(context, "friends", "push_unregister") }
                        .onSuccess { prefs.edit().remove("registration").apply() }
                }
                if (!signedIn) context.getSharedPreferences(CHANNEL, 0).edit().clear().apply()
            }
        } else if (scheduler.getPendingJob(ID) == null) {
            scheduler.schedule(JobInfo.Builder(ID, ComponentName(context, FriendAlertJob::class.java))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setPeriodic(15 * 60_000L)
                .setPersisted(true)
                .build())
        }
    }

    fun refresh(context: Context, background: Boolean = false, done: () -> Unit = {}) {
        val app = context.applicationContext
        worker.execute {
            try {
                if (!enabled(app) || app.getSharedPreferences("offline_mode", 0).getBoolean("manual", false))
                    return@execute
                val account = request(app, "getAccount")
                if (!account.optBoolean("signed_in") || account.optString("status") == "expired") {
                    configure(app, false)
                    return@execute
                }
                registerPush(app)
                val count = account.optInt("unread_notifications", -1)
                val manager = app.getSystemService(NotificationManager::class.java)
                if (!background && count == 0) {
                    lastCount = 0
                    manager.cancel(ID)
                    return@execute
                }
                val now = SystemClock.elapsedRealtime()
                if (!background && (count < 0 || (count == lastCount && now - lastCheck < 25_000)))
                    return@execute
                val inbox = request(app, "friends")
                // Discard a response if the account changed while the IPC request was queued.
                val current = request(app, "getAccount")
                if (!current.optBoolean("signed_in") || current.optString("email") != account.optString("email"))
                    return@execute
                val items = inbox.getJSONArray("notifications")
                val unread = (0 until items.length()).map { items.getJSONObject(it) }
                    .filter { it.optBoolean("unread") }
                lastCheck = now
                lastCount = unread.size
                if (unread.isEmpty()) {
                    manager.cancel(ID)
                    return@execute
                }
                val prefs = app.getSharedPreferences(CHANNEL, 0)
                val newest = unread.first().getLong("seq")
                val previous = prefs.getLong("latest", 0)
                val active = manager.activeNotifications.any { it.id == ID }
                if (newest <= previous && (!active || (newest == prefs.getLong("shown", 0) &&
                        unread.size == prefs.getInt("count", 0)))) return@execute
                val lines = unread.take(4).map { item ->
                    val name = item.getString("display_name")
                    when (item.getString("kind")) {
                        "request" -> "Заявка в друзья от $name"
                        "accepted" -> "Теперь вы друзья с $name"
                        "recommend" -> "$name советует «${item.getString("title")}»"
                        else -> "$name благодарит за «${item.getString("title")}»"
                    }
                }
                val open = Intent(Intent.ACTION_VIEW, Uri.parse("app://aniparser/notifications"),
                    app, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
                val notification = Notification.Builder(app, CHANNEL)
                    .setSmallIcon(R.drawable.ic_friend_notification)
                    .setColor(0xff1ed760.toInt())
                    .setContentTitle(if (unread.size == 1) "Друзья · AniParser" else "Друзья · Новых событий: ${unread.size}")
                    .setContentText(lines.first())
                    .setStyle(Notification.BigTextStyle().bigText(lines.joinToString("\n")))
                    .setNumber(unread.size)
                    .setVisibility(Notification.VISIBILITY_PRIVATE)
                    .setOnlyAlertOnce(newest <= previous)
                    .setAutoCancel(true)
                    .setContentIntent(PendingIntent.getActivity(app, ID, open, PendingIntent.FLAG_IMMUTABLE))
                    .build()
                if (enabled(app)) {
                    manager.notify(ID, notification)
                    prefs.edit().putLong("latest", maxOf(previous, newest)).putLong("shown", newest)
                        .putInt("count", unread.size).apply()
                }
            } catch (_: Exception) {
                // The next sync or scheduled job retries without recording failed deliveries.
            } finally {
                done()
            }
        }
    }

    private fun registerPush(app: Context) {
        if (FirebaseApp.getApps(app).isEmpty()) return
        runCatching {
            FirebaseMessaging.getInstance().token.addOnSuccessListener(worker) { token ->
                runCatching { saveRegistration(app, token) }
            }
        }
    }

    private fun saveRegistration(app: Context, token: String) {
        if (!enabled(app) || app.getSharedPreferences("offline_mode", 0).getBoolean("manual", false)) return
        val account = request(app, "getAccount")
        if (!account.optBoolean("signed_in")) return
        val devices = account.optJSONArray("devices")
        val device = devices?.let { list ->
            (0 until list.length()).map { list.getJSONObject(it) }
                .firstOrNull { it.optBoolean("current") }?.getString("id")
        }.orEmpty()
        val key = MessageDigest.getInstance("SHA-256")
            .digest((account.getString("email") + "|" + device + "|" + token).toByteArray())
            .joinToString("") { "%02x".format(it) }
        val prefs = app.getSharedPreferences(CHANNEL, 0)
        if (prefs.getString("registration", null) == key &&
            System.currentTimeMillis() - prefs.getLong("registered", 0) in 0L..86_400_000L) return
        request(app, "friends", "push_register", token)
        prefs.edit().putString("registration", key).putLong("registered", System.currentTimeMillis()).apply()
    }

    private fun request(app: Context, method: String, action: String = "inbox",
                        token: String? = null): JSONObject = LocalSocket().use { socket ->
        socket.connect(LocalSocketAddress(CoreService.endpoint(app), LocalSocketAddress.Namespace.FILESYSTEM))
        socket.soTimeout = 30_000
        val body = JSONObject().put("id", 1).put("method", method)
        if (method == "friends") body.put("action", action)
        if (token != null) body.put("push_token", token)
        socket.outputStream.write((body.toString() + "\n").toByteArray())
        val reply = JSONObject(socket.inputStream.bufferedReader().readLine() ?: error("No reply"))
        if (!reply.optBoolean("ok") && reply.optInt("status") in listOf(401, 403)) configure(app, false)
        check(reply.optBoolean("ok"))
        reply.getJSONObject("account")
    }
}

// Bind only for the duration of a network-constrained job. Starting the download
// foreground service here would unnecessarily display a second notification.
open class FriendAlertJob : JobService() {
    private val main = Handler(Looper.getMainLooper())
    private var connection: ServiceConnection? = null

    override fun onStartJob(params: JobParameters): Boolean {
        if (!FriendAlerts.enabled(this) || getSharedPreferences("offline_mode", 0).getBoolean("manual", false))
            return false
        val service = object : ServiceConnection {
            fun finish() {
                if (connection !== this) return
                release()
                jobFinished(params, false)
            }
            override fun onServiceConnected(name: ComponentName, binder: IBinder) {
                val reply = Messenger(Handler(Looper.getMainLooper()) { message ->
                    if (connection === this && message.what == CoreService.READY) {
                        FriendAlerts.refresh(applicationContext, true) { main.post { finish() } }
                    } else finish()
                    true
                })
                try {
                    Messenger(binder).send(Message.obtain().apply { replyTo = reply })
                } catch (_: android.os.RemoteException) {
                    finish()
                }
            }
            override fun onServiceDisconnected(name: ComponentName) = finish()
            override fun onBindingDied(name: ComponentName) = finish()
            override fun onNullBinding(name: ComponentName) = finish()
        }
        if (!bindService(Intent(this, CoreService::class.java), service, Context.BIND_AUTO_CREATE)) return false
        connection = service
        main.postDelayed({ service.finish() }, 55_000L)
        return true
    }

    private fun release() {
        main.removeCallbacksAndMessages(null)
        connection?.let { unbindService(it) }
        connection = null
    }

    override fun onStopJob(params: JobParameters): Boolean {
        release()
        return false
    }
}
