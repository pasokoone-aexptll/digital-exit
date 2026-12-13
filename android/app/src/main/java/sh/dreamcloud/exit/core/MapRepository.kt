package sh.dreamcloud.exit.core

import org.json.JSONArray
import org.json.JSONObject

class MapRepository(private val api: StreetCalling) {
    private val presencePoller = PresencePoller()
    var street: JSONObject? = null; private set
    var presence: JSONObject? = null; private set
    var pins: JSONObject? = null; private set
    var chat: JSONObject? = null; private set
    var stateKey: String? = null; private set

    fun refresh(visible: Boolean, nowMillis: Long, signal: String? = null) {
        if (!visible) return
        try {
            if (street == null) street = api.call("street_get")
            if (signal == null && presencePoller.shouldFetch(true, nowMillis)) presence = api.call("presence_get")
            if (signal == null || signal == "pin") pins = api.call("pin_list")
            if (signal == null || signal == "chat") chat = api.call("chat_list")
            stateKey = null
        } catch (failure: ClientFailure) {
            stateKey = if (failure.reason == "offline") "st.offline" else "st.error"
        } catch (_: ApiFailure) { stateKey = "st.error" }
    }
    fun messagesOldestFirst(): List<JSONObject> {
        val values = chat?.optJSONArray("messages") ?: JSONArray()
        return (values.length() - 1 downTo 0).map(values::getJSONObject)
    }
}
