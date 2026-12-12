package sh.dreamcloud.exit.core

import android.app.Activity
import android.nfc.NdefMessage
import android.nfc.NdefRecord
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.nfc.tech.Ndef

object StickerRecord {
    private val id = Regex("DX1-[A-Z0-9]{16}")
    fun identifier(message: NdefMessage?): String? {
        val records = message?.records ?: return null
        if (records.size != 1) return null
        val record = records[0]
        if (record.tnf != NdefRecord.TNF_WELL_KNOWN || !record.type.contentEquals(NdefRecord.RTD_TEXT)) return null
        val bytes = record.payload
        if (bytes.size != 23 || bytes[0] != 2.toByte() || bytes[1] != 'e'.code.toByte() || bytes[2] != 'n'.code.toByte()) return null
        val text = bytes.copyOfRange(3, bytes.size).toString(Charsets.UTF_8)
        return text.takeIf(id::matches)
    }
}

class StickerReader(private val activity: Activity, private val onResult: (String?) -> Unit) : NfcAdapter.ReaderCallback {
    private val adapter = NfcAdapter.getDefaultAdapter(activity)
    fun start(): Boolean {
        val nfc = adapter ?: return false
        if (!nfc.isEnabled) return false
        nfc.enableReaderMode(activity, this, NfcAdapter.FLAG_READER_NFC_A or NfcAdapter.FLAG_READER_NFC_B or
            NfcAdapter.FLAG_READER_NFC_F or NfcAdapter.FLAG_READER_NFC_V, null)
        return true
    }
    fun stop() { adapter?.disableReaderMode(activity) }
    override fun onTagDiscovered(tag: Tag) {
        val id = try {
            val ndef = Ndef.get(tag) ?: throw IllegalArgumentException()
            ndef.connect()
            try { StickerRecord.identifier(ndef.ndefMessage) } finally { ndef.close() }
        } catch (_: Exception) { null }
        activity.runOnUiThread { onResult(id) }
    }
}
