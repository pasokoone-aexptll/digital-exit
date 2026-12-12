package sh.dreamcloud.exit.core

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.security.MessageDigest
import java.util.UUID

/** Persists only decisions and grid centers. Raw observed coordinates are never accepted. */
class IntentStore(context: Context, endpoint: String, sessionId: UUID) {
    private val directory = File(context.filesDir, "intent").apply { mkdirs() }
    private val digest = MessageDigest.getInstance("SHA-256").digest("$endpoint\n${sessionId.toString().lowercase()}".toByteArray())
    private val file = File(directory, digest.joinToString("") { "%02x".format(it) } + ".json")
    private var active = true
    @Synchronized fun read(): JSONObject {
        if (!active) throw ClientFailure("stale_session")
        return if (file.exists()) JSONObject(file.readText()) else JSONObject().put("commands", JSONArray())
    }
    @Synchronized fun replace(value: JSONObject) {
        if (!active) throw ClientFailure("stale_session")
        if (value.has("lat") || value.has("lon") || value.has("latitude") || value.has("longitude")) throw ClientFailure("storage")
        val temp = File(directory, file.name + ".tmp")
        temp.writeText(value.toString())
        if (!temp.renameTo(file)) { temp.delete(); throw ClientFailure("storage") }
    }
    @Synchronized fun update(change: (JSONObject) -> Unit) { val value = read(); change(value); replace(value) }
    @Synchronized fun nextObservation(visitId: UUID): Int {
        var next = 0
        update {
            if (it.has("exit")) throw ClientFailure("busy")
            next = it.optInt("last_observation_number", 0) + 1
            it.put("visit", visitId.toString()).put("last_observation_number", next)
        }
        return next
    }
    @Synchronized fun erase() { if (file.exists() && !file.delete()) throw ClientFailure("storage"); active = false }
}
