package ru.aniparser.aniparser_mobile

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.util.Log
import org.json.JSONObject
import ru.aniparser.core.DownloadWorker

internal class BackgroundDownloads(context: Context) {
    private val connectivity = context.getSystemService(ConnectivityManager::class.java)
    private val worker = DownloadWorker(context.filesDir, ::request) { message, error ->
        Log.w("AniParser", message, error)
    }

    fun close() = worker.close()
    fun interruptPending() = worker.interruptPending()
    fun poll(coreReady: Boolean) = worker.poll(coreReady,
        connectivity.getNetworkCapabilities(connectivity.activeNetwork)
            ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true)

    private fun request(message: JSONObject, timeout: Int): JSONObject =
        CoreService.session().request(message, timeout)
}
