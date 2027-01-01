package ru.aniparser.aniparser_mobile

import org.junit.Assert.*
import org.junit.Test

class SessionSlotTest {
    private class Socket(var open: Boolean = true)

    @Test fun eofInvalidatesReadyAndLateCallbacksCannotRetireReplacement() {
        val slot = SessionSlot<Socket> { it.open }
        val original = Socket()
        slot.install(original)
        assertSame(original, slot.live)
        original.open = false
        assertNull(slot.live)
        assertTrue(slot.retire(original))
        val replacement = Socket()
        slot.install(replacement)
        assertFalse(slot.retire(original))
        assertSame(replacement, slot.live)
        assertSame(replacement, slot.clear())
        assertFalse(slot.retire(replacement))
        assertNull(slot.live)
    }
}
