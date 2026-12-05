package ru.aniparser.aniparser_mobile

import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.RemoteException
import android.os.SystemClock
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
        const val READ_LOGS = 2
        const val CLEAR_LOGS = 3
        const val LOGS = "logs"

        fun endpoint(context: Context) = File(context.filesDir, "core.sock").absolutePath
    }

    private external fun startServer(endpoint: String): Boolean
    private external fun stopServer()
    private external fun captureCoreLogs()
    private external fun readCoreLogs(clear: Boolean): ByteArray?
    private var running = false
    private var libraryLoaded = false
    private val lifecycleLog = ArrayDeque<String>()

    private fun record(message: String, level: String = "info") {
        if (lifecycleLog.size == 16) lifecycleLog.removeFirst()
        lifecycleLog.addLast("${System.currentTimeMillis()}\t$level\t$message")
    }

    private fun readLogs(clear: Boolean = false): String {
        if (clear) lifecycleLog.clear()
        val native = if (libraryLoaded) readCoreLogs(clear)?.toString(Charsets.UTF_8) else null
        return (lifecycleLog.asSequence() + native.orEmpty().lineSequence())
            .filter { it.isNotEmpty() }
            .sortedBy { it.substringBefore('\t').toLong() }
            .joinToString("\n")
    }

    private fun logReply(what: Int, clear: Boolean = false): Message =
        Message.obtain(null, what).apply {
            data = Bundle().apply { putString(LOGS, readLogs(clear)) }
        }

    private val readiness = Messenger(Handler(Looper.getMainLooper()) { message ->
        val requester = message.replyTo
        val operation = message.what
        lifecycle.execute {
            try {
                val reply = when (operation) {
                    READ_LOGS -> logReply(READ_LOGS)
                    CLEAR_LOGS -> logReply(CLEAR_LOGS, clear = true)
                    else -> if (running) Message.obtain(null, READY) else logReply(0)
                }
                requester?.send(reply)
            } catch (_: RemoteException) {
                // Activity was destroyed while the service was starting.
            }
        }
        true
    })

    override fun onCreate() {
        super.onCreate()
        lifecycle.execute {
            val started = SystemClock.elapsedRealtime()
            fun elapsed() = SystemClock.elapsedRealtime() - started
            record("Запуск сервиса ядра")
            try {
                System.loadLibrary("aniparser_service")
                captureCoreLogs()
                libraryLoaded = true
                prepareEnvironment()
                record("Хранилище сертификатов готово · ${elapsed()} мс")
                running = startServer(endpoint(this))
                if (running) {
                    record("IPC готов · ${elapsed()} мс")
                } else {
                    record("Не удалось запустить IPC · ${elapsed()} мс", "error")
                }
            } catch (e: Exception) {
                record("Ошибка запуска · ${e.javaClass.simpleName} · ${elapsed()} мс", "error")
                Log.e("AniParser", "IPC startup failed", e)
            } catch (e: UnsatisfiedLinkError) {
                record("Нативная библиотека недоступна · ${elapsed()} мс", "error")
                Log.e("AniParser", "Core service library unavailable", e)
            }
        }
    }

    override fun onBind(intent: Intent): IBinder = readiness.binder

    override fun onDestroy() {
        lifecycle.execute {
            if (running) {
                record("Остановка сервиса ядра")
                stopServer()
                running = false
            }
        }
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
