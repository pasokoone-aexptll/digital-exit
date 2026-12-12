package sh.dreamcloud.exit

import android.nfc.NdefMessage
import org.junit.Assert.*
import org.junit.Test
import sh.dreamcloud.exit.core.*

class StickerWriteFlowTest {
    private val id = "DX1-ABCDEFGHIJKLMNOP"
    @Test fun locksOnlyAfterMatchingReadback() {
        val fake = object : WritableSticker {
            var value: NdefMessage? = null
            var locked = false
            override fun write(message: NdefMessage) { value = message }
            override fun read() = value
            override fun lock() { locked = true }
        }
        assertTrue(StickerWriteFlow(fake).execute(id))
        assertTrue(fake.locked)
    }
    @Test fun mismatchingReadbackIsNotLocked() {
        val fake = object : WritableSticker {
            var locked = false
            override fun write(message: NdefMessage) {}
            override fun read(): NdefMessage? = null
            override fun lock() { locked = true }
        }
        assertFalse(StickerWriteFlow(fake).execute(id))
        assertFalse(fake.locked)
    }
}
