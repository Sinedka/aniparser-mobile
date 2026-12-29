package ru.aniparser.aniparser_mobile

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.DocumentsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors

/** The system picker grants temporary access only to the chosen document or tree. */
class VideoExport(private val activity: Activity, messenger: BinaryMessenger) {
    companion object {
        const val REQUEST = 16821
        private const val MIME = "video/mp4"
    }

    private val channel = MethodChannel(messenger, "aniparser/export")
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pending: MethodChannel.Result? = null
    private var videos = emptyList<Pair<File, String>>()
    @Volatile private var cancelled = false

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "cancel" -> {
                    cancelled = true
                    result.success(null)
                }
                "export" -> {
                    if (pending != null) {
                        result.error("busy", "Экспорт уже выполняется", null)
                        return@setMethodCallHandler
                    }
                    val items = call.arguments as? List<*>
                    videos = items.orEmpty().mapNotNull { item ->
                        val entry = item as? Map<*, *> ?: return@mapNotNull null
                        val path = entry["path"] as? String ?: return@mapNotNull null
                        val name = entry["name"] as? String ?: return@mapNotNull null
                        File(path) to name
                    }
                    if (videos.isEmpty() || videos.size != items?.size) {
                        result.error("empty", "Не выбраны видео для экспорта", null)
                        return@setMethodCallHandler
                    }
                    cancelled = false
                    pending = result
                    val intent = if (videos.size == 1) {
                        Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = MIME
                            putExtra(Intent.EXTRA_TITLE, videos.first().second)
                        }
                    } else Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                    try {
                        activity.startActivityForResult(intent, REQUEST)
                    } catch (_: RuntimeException) {
                        finish(null, "Не удалось открыть приложение «Файлы»")
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun picked(code: Int, data: Intent?) {
        if (pending == null) return
        val destination = data?.data
        if (code != Activity.RESULT_OK || destination == null) {
            finish(null)
            return
        }
        val batch = videos
        worker.execute {
            var completed = 0
            var failure: String? = null
            val resolver = activity.contentResolver
            try {
                val parent = if (batch.size == 1) null else DocumentsContract.buildDocumentUriUsingTree(
                    destination, DocumentsContract.getTreeDocumentId(destination)
                )
                val directory = File(activity.filesDir, "downloads").canonicalFile
                val buffer = ByteArray(256 * 1024)
                for ((source, name) in batch) {
                    var target: Uri? = if (parent == null) destination else null
                    try {
                        if (cancelled) break
                        val file = source.canonicalFile
                        if (!file.startsWith(directory) || !file.extension.equals("mp4", true) ||
                            !file.isFile || file.length() == 0L
                        ) throw java.io.FileNotFoundException()
                        val size = file.length()
                        if (parent != null) {
                            target = DocumentsContract.createDocument(resolver, parent, MIME, name)
                        }
                        val output = target ?: throw IOException()
                        var copied = 0L
                        var last = 0L
                        val index = completed
                        file.inputStream().use { input ->
                            (resolver.openOutputStream(output, "w") ?: throw IOException()).use { sink ->
                                while (!cancelled) {
                                    val read = input.read(buffer)
                                    if (read < 0) break
                                    sink.write(buffer, 0, read)
                                    copied += read
                                    val now = SystemClock.elapsedRealtime()
                                    if (now - last >= 200) {
                                        last = now
                                        val progress = listOf(index.toLong(), copied, size)
                                        main.post { if (pending != null) channel.invokeMethod("progress", progress) }
                                    }
                                }
                            }
                        }
                        if (cancelled) break
                        if (copied != size) throw IOException()
                        target = null
                        completed++
                    } finally {
                        // Only the unfinished copy created for this operation is removed.
                        target?.let { runCatching { DocumentsContract.deleteDocument(resolver, it) } }
                    }
                }
            } catch (_: SecurityException) {
                failure = "Нет доступа к месту сохранения"
            } catch (_: java.io.FileNotFoundException) {
                failure = "Не удалось открыть видео или место сохранения"
            } catch (_: Exception) {
                failure = "Ошибка копирования. Проверьте свободное место и доступ к папке"
            }
            main.post {
                finish(mapOf("count" to completed, "cancelled" to cancelled, "error" to failure))
            }
        }
    }

    private fun finish(value: Any?, error: String? = null) {
        val result = pending ?: return
        pending = null
        videos = emptyList()
        if (error == null) result.success(value) else result.error("export", error, null)
    }

    fun close() {
        cancelled = true
        channel.setMethodCallHandler(null)
        worker.shutdown()
        finish(null)
    }
}
