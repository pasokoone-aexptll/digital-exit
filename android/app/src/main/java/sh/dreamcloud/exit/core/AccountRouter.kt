package sh.dreamcloud.exit.core

import org.json.JSONObject

data class AccountAccess(
    val status: String,
    val missing: List<String>,
    val consented: Boolean,
    val operator: Boolean,
    val review: Boolean,
    val hiddenImages: List<String> = emptyList(),
) {
    fun showRegisteredNotice(creating: Boolean) = creating && member
    val member: Boolean get() = status != "unregistered"
    companion object {
        private val statuses = setOf("unregistered", "consent_required", "setup_required", "active", "suspended", "withdrawn")
        private val missingOrder = listOf("name", "avatar", "street_icon")
        fun parse(value: JSONObject): AccountAccess {
            try {
                val status = value.getString("status")
                if (status !in statuses) throw ClientFailure("invalid_response")
                val missing = if (status == "setup_required") {
                    val array = value.getJSONArray("missing")
                    (0 until array.length()).map(array::getString)
                } else emptyList()
                if (status == "setup_required" && (missing.isEmpty() || missingOrder.filter { it in missing } != missing)) throw ClientFailure("invalid_response")
                return AccountAccess(status, missing, value.getBoolean("consented"), value.getBoolean("operator"), value.getBoolean("review"), value.optJSONArray("hidden_images")?.let { rows -> (0 until rows.length()).map(rows::getString) }.orEmpty())
            } catch (_: Exception) { throw ClientFailure("invalid_response") }
        }
    }
    fun destination() = when (status) {
        "unregistered" -> if (consented) "invite_scan" else "consent"
        "consent_required" -> "consent"
        "setup_required" -> when (missing.first()) {
            "name" -> "setup_name"
            "avatar" -> "setup_avatar"
            else -> "setup_icon"
        }
        "active" -> "home"
        else -> "blocked_access"
    }
}

class AccountRouter(private val auth: AuthSession, private val makeApi: () -> StreetCalling) {
    var destination = "launch"; private set
    var stateKey: String? = null; private set
    var account: AccountAccess? = null; private set
    fun refresh() {
        val generation = auth.generation
        if (auth.current() == null) { account = null; destination = "welcome"; stateKey = null; return }
        try {
            val next = AccountAccess.parse(makeApi().call("account_access"))
            if (generation != auth.generation) throw ClientFailure("stale_session")
            val previous = account?.status
            account = next; stateKey = null
            destination = if (next.status == "active" && previous == "setup_required") "welcome_done" else next.destination()
        } catch (failure: ApiFailure) {
            if (failure.word == "unauthorized" && generation == auth.generation) auth.clear()
            else stateKey = "st.offline"
        } catch (failure: ClientFailure) {
            if (failure.reason != "stale_session") stateKey = "st.offline"
        }
    }
    fun finishWelcome() { if (destination == "welcome_done") destination = "home" }
}
