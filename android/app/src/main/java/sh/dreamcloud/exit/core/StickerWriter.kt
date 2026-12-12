package sh.dreamcloud.exit.core

import android.nfc.NdefMessage
import android.nfc.NdefRecord
import android.nfc.Tag
import android.nfc.tech.Ndef
import android.nfc.tech.NdefFormatable

interface WritableSticker {
    fun write(message: NdefMessage)
    fun read(): NdefMessage?
    fun lock()
}

/** The server must be told the result only after a successful readback and lock. */
class StickerWriteFlow(private val target: WritableSticker) {
    fun execute(identifier: String): Boolean {
        require(Regex("DX1-[A-Z0-9]{16}").matches(identifier))
        val message = NdefMessage(arrayOf(NdefRecord.createTextRecord("en", identifier)))
        target.write(message)
        if (StickerRecord.identifier(target.read()) != identifier) return false
        target.lock()
        return true
    }
}

class AndroidWritableSticker(private val tag: Tag) : WritableSticker {
    override fun write(message: NdefMessage) {
        val ndef = Ndef.get(tag)
        if (ndef != null) {
            ndef.connect()
            try {
                require(ndef.isWritable && ndef.maxSize >= message.toByteArray().size)
                ndef.writeNdefMessage(message)
            } finally { ndef.close() }
        } else {
            val formatable = NdefFormatable.get(tag) ?: throw IllegalArgumentException("not_ndef")
            formatable.connect()
            try { formatable.format(message) } finally { formatable.close() }
        }
    }
    override fun read(): NdefMessage? {
        val ndef = Ndef.get(tag) ?: return null
        ndef.connect()
        return try { ndef.ndefMessage } finally { ndef.close() }
    }
    override fun lock() {
        val ndef = Ndef.get(tag) ?: throw IllegalArgumentException("not_ndef")
        ndef.connect()
        try { require(ndef.canMakeReadOnly()); require(ndef.makeReadOnly()) } finally { ndef.close() }
    }
}
