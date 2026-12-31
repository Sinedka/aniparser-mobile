package ru.aniparser.aniparser_mobile

import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.content.ComponentName
import android.os.Build
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

// Push is only a wakeup. Never render remote text or trust a remote account ID.
class FriendMessagingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) = wake()
    override fun onDeletedMessages() = wake()
    override fun onMessageReceived(message: RemoteMessage) {
        if (message.data["type"] == "friends") wake()
    }

    private fun wake() {
        val scheduler = getSystemService(JobScheduler::class.java)
        if (scheduler.getPendingJob(731) == null || !FriendAlerts.enabled(this)) return
        fun job() = JobInfo.Builder(732, ComponentName(this, FriendPushJob::class.java))
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
        if (Build.VERSION.SDK_INT >= 31 &&
            runCatching { scheduler.schedule(job().setExpedited(true).build()) }.getOrNull() ==
                JobScheduler.RESULT_SUCCESS) return
        scheduler.schedule(job().setOverrideDeadline(0).build())
    }
}

// Separate service instances keep concurrent periodic and push job bindings independent.
class FriendPushJob : FriendAlertJob()
