package ru.aniparser.aniparser_mobile

import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.system.Os
import android.system.OsConstants
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.concurrent.CompletableFuture
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import org.json.JSONObject

/** The application owns both ends of a private socket pair. Dart uses numeric
 * IDs, background operations use strings, and all writes share one FIFO. */
internal class CoreSession(
    private val descriptor: ParcelFileDescriptor,
    private val onClosed: (CoreSession) -> Unit,
) {
    private val input = ParcelFileDescriptor.AutoCloseInputStream(descriptor).bufferedReader()
    private val output = ParcelFileDescriptor.AutoCloseOutputStream(
        ParcelFileDescriptor.dup(descriptor.fileDescriptor))
    private val main = Handler(Looper.getMainLooper())
    private val writer = Executors.newSingleThreadExecutor()
    private val pending = ConcurrentHashMap<String, CompletableFuture<JSONObject>>()
    private val sequence = AtomicLong()
    private val closed = AtomicBoolean()
    val isOpen get() = !closed.get()
    @Volatile private var channel: MethodChannel? = null
    private var syncId: Long? = null

    init {
        Thread({
            try {
                while (!closed.get()) {
                    val line = input.readLine() ?: break
                    val reply = JSONObject(line)
                    when (val id = reply.opt("id")) {
                        is String -> {
                            if (reply.optBoolean("refreshing") && reply.isNull("anime")) continue
                            pending.remove(id)?.complete(reply)
                        }
                        is Number -> {
                            val target = channel ?: continue
                            main.post { if (channel === target) target.invokeMethod("frame", line) }
                        }
                    }
                }
            } catch (_: Exception) {
                // All outstanding requests fail together on transport loss.
            } finally {
                close()
            }
        }, "Core replies").start()
    }

    private fun write(line: String, done: (Throwable?) -> Unit) {
        try {
            writer.execute {
                val failure = runCatching {
                    check(!closed.get())
                    output.write((line + "\n").toByteArray())
                }.exceptionOrNull()
                done(failure)
                if (failure != null) close()
            }
        } catch (error: java.util.concurrent.RejectedExecutionException) {
            done(error)
        }
    }

    fun sendFrame(target: MethodChannel, line: String, result: MethodChannel.Result) {
        check(!closed.get())
        channel = target
        if (line.contains("\"subscribeSync\"")) syncId = JSONObject(line).getLong("id")
        write(line) { error ->
            main.post {
                if (error == null) result.success(null)
                else result.error("ipc", "Нет связи с ядром", null)
            }
        }
    }

    fun detach(target: MethodChannel) {
        if (channel !== target) return
        channel = null
        syncId?.let {
            write(JSONObject().put("id", "detach").put("method", "unsubscribeSync")
                .put("target_id", it).toString()) {}
        }
        syncId = null
    }

    fun request(message: JSONObject, timeout: Int): JSONObject {
        check(!closed.get())
        val id = "job:${sequence.incrementAndGet()}"
        val response = CompletableFuture<JSONObject>()
        pending[id] = response
        try {
            write(message.put("id", id).toString()) { error ->
                if (error != null) response.completeExceptionally(error)
            }
            return response.get(timeout.toLong(), TimeUnit.MILLISECONDS)
        } finally {
            pending.remove(id)
        }
    }

    fun close() {
        if (!closed.compareAndSet(false, true)) return
        writer.shutdown()
        runCatching { Os.shutdown(descriptor.fileDescriptor, OsConstants.SHUT_RDWR) }
        runCatching { output.close() }
        runCatching { input.close() }
        pending.values.forEach { it.completeExceptionally(IOException("Core stopped")) }
        main.post {
            channel?.invokeMethod("closed", null)
            channel = null
        }
        onClosed(this)
    }
}
