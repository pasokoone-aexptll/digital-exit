package sh.dreamcloud.exit.core

import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.util.UUID

class CommandClient(private val api: StreetCalling, private val intent: IntentStore, private val clock: ServerClock,
    private val connection: ConnectionState = ConnectionState()) {
    private val kinds = setOf("invite_create", "chat_send", "pin_create", "pin_edit", "pin_delete", "pin_attend", "sticker_create")
    @Synchronized fun submit(kind: String, body: JSONObject): JSONObject {
        require(kind in kinds)
        if (connection.offline) throw ClientFailure("offline")
        val commands = intent.read().optJSONArray("commands") ?: JSONArray()
        var pending: JSONObject? = (0 until commands.length()).map { commands.getJSONObject(it) }
            .firstOrNull { it.getString("kind") == kind && it.getJSONObject("body").toString() == body.toString() }
        if (pending != null && clock.now().isAfter(Instant.parse(pending.getString("accept_until")))) {
            val status = status(pending.getString("id"))
            if (status.optBoolean("completed")) return status.getJSONObject("result")
            if (status.optBoolean("expired") || status.optBoolean("canceled")) pending = null
        }
        if (pending == null) {
            val prepared = api.call("command_prepare", JSONObject().put("kind", kind))
            pending = JSONObject().put("id", prepared.getString("id")).put("kind", kind)
                .put("body", body).put("accept_until", prepared.getString("accept_until"))
            val created = pending
            intent.update { it.optJSONArray("commands")?.put(created) ?: it.put("commands", JSONArray().put(created)) }
        }
        val id = pending.getString("id")
        return try {
            val result = api.call("command_execute", JSONObject().put("id", id).put("body", body))
            remove(id); result
        } catch (failure: ApiFailure) {
            if (failure.word == "not_found" || failure.word == "attempt_expired") remove(id)
            throw failure
        }
    }
    fun status(id: String): JSONObject {
        val result = try { api.call("command_status", JSONObject().put("id", id)) }
        catch (failure: ApiFailure) {
            if (failure.word == "not_found") JSONObject().put("expired", true) else throw failure
        }
        if (result.optBoolean("completed") || result.optBoolean("expired") || result.optBoolean("canceled")) remove(id)
        return result
    }
    /** A restart checks status only; it never executes a saved command again. */
    fun restore(): Map<UUID, JSONObject> {
        val snapshot = intent.read().optJSONArray("commands") ?: JSONArray()
        return (0 until snapshot.length()).associate { index ->
            val id = UUID.fromString(snapshot.getJSONObject(index).getString("id"))
            id to status(id.toString())
        }
    }
    private fun remove(id: String) {
        intent.update { record ->
            val old = record.optJSONArray("commands") ?: JSONArray()
            val next = JSONArray()
            for (index in 0 until old.length()) if (old.getJSONObject(index).getString("id") != id) next.put(old.getJSONObject(index))
            record.put("commands", next)
        }
    }
}
