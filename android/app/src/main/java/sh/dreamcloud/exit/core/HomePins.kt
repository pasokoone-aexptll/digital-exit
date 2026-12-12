package sh.dreamcloud.exit.core

import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant

enum class HomeSection { MINE, RECRUITING, PLAIN, JOINED }

object HomePins {
    fun section(pin: JSONObject): HomeSection = when {
        pin.optString("my_state") == "host" -> HomeSection.MINE
        !pin.optBoolean("recruiting") -> HomeSection.PLAIN
        pin.optString("my_state") in setOf("planned", "arrived") -> HomeSection.JOINED
        else -> HomeSection.RECRUITING
    }

    fun rows(response: JSONObject, section: HomeSection, now: Instant): List<JSONObject> {
        val pins = response.optJSONArray("pins") ?: JSONArray()
        return (0 until pins.length()).map(pins::getJSONObject).filter { pin ->
            val expiry = runCatching { Instant.parse(pin.getString("expires_at")) }.getOrNull()
            expiry != null && expiry.isAfter(now) && section(pin) == section
        }.sortedByDescending { it.optString("created_at") }
    }
}
