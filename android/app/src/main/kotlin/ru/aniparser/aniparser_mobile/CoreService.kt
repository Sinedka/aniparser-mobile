package ru.aniparser.aniparser_mobile

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.net.Uri
import android.os.PowerManager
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
import java.nio.file.Files
import java.security.KeyStore
import java.util.concurrent.Executors
import java.util.zip.ZipInputStream

class CoreService : Service() {
    companion object {
        private val lifecycle = Executors.newSingleThreadExecutor()
        const val READY = 1
        private const val DOWNLOADS = "downloads"
        private const val NOTIFICATION_ID = 2
        const val READ_LOGS = 2
        const val CLEAR_LOGS = 3
        const val LOGS = "logs"

        private val sessions = SessionSlot<CoreSession> { it.isOpen }
        internal fun isReady() = sessions.live != null
        internal fun session() = checkNotNull(sessions.live) { "Core service is unavailable" }
    }

    // Null reads, an empty array forgets, otherwise encrypt before committing.
    @androidx.annotation.Keep
    private fun session(value: ByteArray?): ByteArray {
        val prefs = getSharedPreferences("account", MODE_PRIVATE)
        val alias = "aniparser.session.v1"
        if (value != null && value.isEmpty()) {
            check(prefs.edit().clear().commit())
            return byteArrayOf()
        }
        val saved = prefs.getString("session", null)
        if (value == null && saved == null) return byteArrayOf()
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val key = store.getKey(alias, null) ?: javax.crypto.KeyGenerator
            .getInstance("AES", "AndroidKeyStore").apply {
                init(android.security.keystore.KeyGenParameterSpec.Builder(alias,
                    android.security.keystore.KeyProperties.PURPOSE_ENCRYPT or
                        android.security.keystore.KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes("GCM").setEncryptionPaddings("NoPadding").build())
            }.generateKey()
        val cipher = javax.crypto.Cipher.getInstance("AES/GCM/NoPadding")
        if (value == null) {
            val bytes = Base64.decode(saved!!, Base64.NO_WRAP)
            cipher.init(javax.crypto.Cipher.DECRYPT_MODE, key,
                javax.crypto.spec.GCMParameterSpec(128, bytes, 0, 12))
            return cipher.doFinal(bytes, 12, bytes.size - 12)
        }
        cipher.init(javax.crypto.Cipher.ENCRYPT_MODE, key)
        val sealed = cipher.iv + cipher.doFinal(value)
        check(prefs.edit().putString("session", Base64.encodeToString(sealed, Base64.NO_WRAP)).commit())
        return byteArrayOf()
    }

    private external fun startServer(socket: Int): Boolean
    private external fun stopServer()
    private external fun trimAnimeCache(critical: Boolean)

    @Suppress("DEPRECATION")
    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        // UI_HIDDEN alone is not a low-memory signal.
        if (level < android.content.ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW ||
            level == android.content.ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN) return
        val critical = level == android.content.ComponentCallbacks2.TRIM_MEMORY_RUNNING_CRITICAL ||
            level >= android.content.ComponentCallbacks2.TRIM_MEMORY_MODERATE
        lifecycle.execute { if (running) trimAnimeCache(critical) }
    }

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
                    else -> if (running && isReady()) Message.obtain(null, READY) else logReply(0)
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
                startTransport()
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

    // Only the lifecycle executor may start/stop the native singleton. Never
    // restart directly from the reader thread that the server might be joining.
    private fun startTransport() {
        val pair = android.os.ParcelFileDescriptor.createSocketPair()
        try {
            pair[0].use {
                check(startServer(it.fd)) { "Core startup failed" }
                running = true
            }
            sessions.install(CoreSession(pair[1]) { closed ->
                lifecycle.execute { transportLost(closed) }
            })
        } catch (error: Throwable) {
            pair[1].close()
            if (running) stopServer()
            running = false
            throw error
        }
    }

    private var recovering = false
    private var destroyed = false

    private fun transportLost(closed: CoreSession) {
        if (!sessions.retire(closed)) return
        running = false
        recovering = true
        // Native job IDs are scoped to one server. Re-read the durable journal.
        downloads?.close()
        downloads = null
        stopServer()
        record("Обрыв IPC, перезапуск ядра", "error")
        retryTransport(250L)
    }

    private fun retryTransport(delay: Long) {
        main.postDelayed({
            lifecycle.execute {
                if (destroyed || !recovering) return@execute
                try {
                    startTransport()
                    recovering = false
                    record("Соединение с ядром восстановлено")
                } catch (e: Exception) {
                    record("Ошибка восстановления IPC · ${e.javaClass.simpleName}", "error")
                    retryTransport((delay * 2).coerceAtMost(5000L))
                }
            }
        }, delay)
    }

    override fun onBind(intent: Intent): IBinder = readiness.binder

    private var downloads: BackgroundDownloads? = null
    private fun queue() = downloads ?: BackgroundDownloads(this).also { downloads = it }
    private val main = Handler(Looper.getMainLooper())
    private var generation = 0
    private val wakeLock by lazy {
        getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "AniParser:downloads")
            .apply { setReferenceCounted(false) }
    }

    private fun notification(text: String, total: Int = 0, done: Int = 0): Notification {
        val open = Intent(Intent.ACTION_VIEW, Uri.parse("app://aniparser/downloads"), this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return Notification.Builder(this, DOWNLOADS)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle("Загрузки AniParser")
            .setContentText(text)
            .setProgress(total, done, total == 0)
            .setContentIntent(PendingIntent.getActivity(this, 0, open, PendingIntent.FLAG_IMMUTABLE))
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .build()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(DOWNLOADS, "Загрузки", NotificationManager.IMPORTANCE_LOW)
            )
            startForeground(NOTIFICATION_ID, notification("Подготовка загрузок"))
        } catch (e: RuntimeException) {
            Log.e("AniParser", "Cannot start foreground downloads", e)
            lifecycle.execute { queue().interruptPending() }
            finishDownloads(startId)
            return START_NOT_STICKY
        }
        generation = startId
        main.removeCallbacks(poll)
        main.post(poll)
        return START_STICKY
    }

    private val poll = object : Runnable {
        override fun run() {
            val id = generation
            lifecycle.execute {
                if (destroyed) return@execute
                if (recovering || (running && !isReady())) {
                    main.post { if (generation == id) main.postDelayed(this, 1000L) }
                    return@execute
                }
                val status = try {
                    queue().poll(running)
                } catch (e: Exception) {
                    Log.e("AniParser", "Background queue unavailable", e)
                    queue().interruptPending()
                    main.post { if (generation == id) finishDownloads(id) }
                    return@execute
                }
                main.post {
                    // A newly arrived request supersedes a pending idle shutdown.
                    if (generation != id) return@post
                    if (!status.pending) {
                        finishDownloads(id)
                        return@post
                    }
                    if (status.waiting) {
                        releaseLock()
                    } else if (!wakeLock.isHeld) {
                        wakeLock.acquire(600_000L)
                    }
                    val message = if (status.waiting) "Ожидание сети"
                        else "Скачано серий: ${status.done} из ${status.total}"
                    getSystemService(NotificationManager::class.java).notify(
                        NOTIFICATION_ID, notification(message, status.total, status.done)
                    )
                    main.postDelayed(this, if (status.waiting) 5000L else 1000L)
                }
            }
        }
    }

    private fun releaseLock() {
        if (wakeLock.isHeld) wakeLock.release()
    }

    private fun finishDownloads(id: Int) {
        generation = 0
        main.removeCallbacks(poll)
        releaseLock()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelfResult(id)
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        lifecycle.execute { queue().interruptPending() }
        finishDownloads(generation)
    }

    override fun onDestroy() {
        generation = 0
        main.removeCallbacks(poll)
        releaseLock()
        lifecycle.execute {
            destroyed = true
            downloads?.close()
            if (running) {
                record("Остановка сервиса ядра")
                sessions.clear()?.close()
                stopServer()
                running = false
            }
        }
        super.onDestroy()
    }

    private fun prepareEnvironment() {
        Os.setenv("ANIPARSER_DATA_DIR", filesDir.absolutePath, true)
        val ffmpeg = File(applicationInfo.nativeLibraryDir, "libaniparser_ffmpeg.so")
        Os.setenv("ANIPARSER_FFMPEG", ffmpeg.absolutePath, true)
        Os.unsetenv("ANIPARSER_PYTHON_HOME")
        try {
            Os.setenv("ANIPARSER_PYTHON_HOME", preparePython().absolutePath, true)
        } catch (error: Exception) {
            Log.e("AniParser", "Could not prepare yt-dlp runtime", error)
        }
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

    private fun preparePython(): File {
        val abi = when (val architecture = System.getProperty("os.arch")) {
            "aarch64", "arm64" -> "arm64-v8a"
            "x86_64", "amd64" -> "x86_64"
            else -> error("Unsupported media runtime architecture: $architecture")
        }
        val asset = "aniparser-python/$abi"
        val version = assets.open("$asset.version").bufferedReader().use { it.readText().trim() }
        val runtime = File(noBackupFilesDir, "media-python-$abi-$version")
        if (runtime.isDirectory) return runtime.also(::retireMediaRuntimes)

        val staging = Files.createTempDirectory(noBackupFilesDir.toPath(), "media-python-").toFile()
        try {
            ZipInputStream(assets.open("$asset.zip").buffered()).use { archive ->
                while (true) {
                    val entry = archive.nextEntry ?: break
                    val target = staging.toPath().resolve(entry.name).normalize()
                    check(target.startsWith(staging.toPath())) { "Invalid Python asset path" }
                    if (entry.isDirectory) {
                        Files.createDirectories(target)
                    } else {
                        Files.createDirectories(target.parent)
                        Files.copy(archive, target)
                    }
                }
            }
            Os.rename(staging.absolutePath, runtime.absolutePath)
            return runtime.also(::retireMediaRuntimes)
        } finally {
            staging.deleteRecursively()
        }
    }
}
