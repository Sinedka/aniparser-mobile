package ru.aniparser.aniparser_mobile

import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.RemoteException
import android.os.IBinder
import android.system.Os
import android.util.Base64
import android.util.Log
import java.io.File
import java.security.KeyStore
import java.util.concurrent.Executors

class CoreService : Service() {
    companion object {
        private val lifecycle = Executors.newSingleThreadExecutor()
        const val READY = 1

        fun endpoint(context: Context) = File(context.filesDir, "core.sock").absolutePath
    }

    private external fun startServer(endpoint: String): Boolean
    private external fun stopServer()
    private var running = false

    private val readiness = Messenger(Handler(Looper.getMainLooper()) { message ->
        val requester = message.replyTo
        lifecycle.execute {
            try {
                requester?.send(Message.obtain(null, if (running) READY else 0))
            } catch (_: RemoteException) {
                // Activity was destroyed while the service was starting.
            }
        }
        true
    })

    override fun onCreate() {
        super.onCreate()
        lifecycle.execute {
            try {
                System.loadLibrary("aniparser_service")
                prepareEnvironment()
                running = startServer(endpoint(this))
            } catch (e: Exception) {
                Log.e("AniParser", "IPC startup failed", e)
            } catch (e: UnsatisfiedLinkError) {
                Log.e("AniParser", "Core service library unavailable", e)
            }
        }
    }

    override fun onBind(intent: Intent): IBinder = readiness.binder

    override fun onDestroy() {
        lifecycle.execute { if (running) stopServer() }
        super.onDestroy()
    }

    private fun prepareEnvironment() {
        Os.setenv("ANIPARSER_DATA_DIR", filesDir.absolutePath, true)
        // Native OpenSSL consumes PEM trust anchors. Use Android's system CAs.
        val store = KeyStore.getInstance("AndroidCAStore").apply { load(null) }
        val temp = File.createTempFile("trust-", ".pem", cacheDir)
        temp.bufferedWriter().use { out ->
            store.aliases().asSequence().filter { it.startsWith("system:") }.forEach { alias ->
                out.appendLine("-----BEGIN CERTIFICATE-----")
                out.append(Base64.encodeToString(store.getCertificate(alias).encoded, Base64.DEFAULT))
                out.appendLine("-----END CERTIFICATE-----")
            }
        }
        val bundle = File(cacheDir, "aniparser-system-ca.pem")
        Os.rename(temp.absolutePath, bundle.absolutePath)
        Os.setenv("SSL_CERT_FILE", bundle.absolutePath, true)
    }
}
