package ru.aniparser.aniparser_mobile

/** Lifecycle executor is the sole writer. Readers must also check transport liveness. */
internal class SessionSlot<T : Any>(private val open: (T) -> Boolean) {
    @Volatile private var current: T? = null
    val live get() = current?.takeIf(open)

    fun install(session: T) {
        check(current == null)
        current = session
    }

    // Identity is the generation. A late EOF must never tear down its replacement.
    fun retire(session: T): Boolean {
        if (current !== session) return false
        current = null
        return true
    }

    fun clear() = current.also { current = null }
}
