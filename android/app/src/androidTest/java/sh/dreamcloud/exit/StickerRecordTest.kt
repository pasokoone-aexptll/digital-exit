package sh.dreamcloud.exit

import android.nfc.NdefMessage
import android.nfc.NdefRecord
import org.junit.Assert.*
import org.junit.Test
import sh.dreamcloud.exit.core.StickerRecord

class StickerRecordTest {
    @Test fun rejectsWrongKindOrShape() {
        val good = NdefRecord.createTextRecord("en", "DX1-1234567890ABCDEF")
        assertEquals("DX1-1234567890ABCDEF", StickerRecord.identifier(NdefMessage(arrayOf(good))))
        assertNull(StickerRecord.identifier(NdefMessage(arrayOf(good, good))))
        assertNull(StickerRecord.identifier(NdefMessage(arrayOf(NdefRecord.createTextRecord("ja", "DX1-1234567890ABCDEF")))))
        assertNull(StickerRecord.identifier(NdefMessage(arrayOf(NdefRecord.createTextRecord("en", "DX1-1234")))))
    }
}
