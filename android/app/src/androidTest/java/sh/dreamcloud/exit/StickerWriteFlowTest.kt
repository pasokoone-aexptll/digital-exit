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
    @Test fun lockedRetryOnlyAcknowledgesMatchingTag() = kotlinx.coroutines.runBlocking {
        val fake = object : WritableSticker {
            override fun isLocked() = true
            override fun write(message: NdefMessage) = error("unexpected write")
            override fun read() = NdefMessage(arrayOf(android.nfc.NdefRecord.createTextRecord("en", id)))
            override fun lock() = error("unexpected lock")
        }
        assertFalse(verifySticker(fake, "row", "DX1-ABCDEFGHIJKLMNOP".replace("A","Z")) { _, _ -> fail() })
        var calls = 0
        assertTrue(verifySticker(fake, "row", id) { method, args ->
            assertEquals("op_sticker_step", method)
            assertEquals("row", args.getString("id"))
            assertEquals("verified_locked", args.getString("step"))
            calls++
        })
        assertEquals(1, calls)
    }
    @Test fun lostAcknowledgementRetriesWithoutAnotherWrite() = kotlinx.coroutines.runBlocking {
        var writes=0
        var reports=0
        val tag=object:WritableSticker {
            var value:NdefMessage?=null
            var locked=false
            override fun isLocked()=locked
            override fun read()=value
            override fun write(message:NdefMessage){writes++;value=message}
            override fun lock(){locked=true}
        }
        try { verifySticker(tag,"row",id){_,_->reports++;throw ClientFailure("offline")};fail() }
        catch (_:ClientFailure) {}
        assertTrue(tag.locked)
        assertTrue(verifySticker(tag,"row",id){_,_->reports++})
        assertEquals(2,reports)
        assertEquals(1,writes)
    }
}
