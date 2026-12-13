package sh.dreamcloud.exit.core

import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import kotlin.math.sqrt

object MapFeatures {
    private fun coordinates(point: JSONObject) = JSONArray().put(point.getDouble("lon")).put(point.getDouble("lat"))
    private fun feature(geometry: JSONObject, properties: JSONObject = JSONObject()) = JSONObject()
        .put("type", "Feature").put("geometry", geometry).put("properties", properties)
    private fun collection(features: JSONArray) = JSONObject().put("type", "FeatureCollection").put("features", features).toString()
    fun area(street: JSONObject?): String {
        val vertices = street?.optJSONArray("area") ?: return collection(JSONArray())
        if (vertices.length() < 3) return collection(JSONArray())
        val ring = JSONArray()
        for (i in 0 until vertices.length()) ring.put(coordinates(vertices.getJSONObject(i)))
        ring.put(coordinates(vertices.getJSONObject(0)))
        return collection(JSONArray().put(feature(JSONObject().put("type", "Polygon").put("coordinates", JSONArray().put(ring)))))
    }
    fun stickers(street: JSONObject?): String {
        val rows = street?.optJSONArray("stickers") ?: return collection(JSONArray())
        val features = JSONArray()
        for (i in 0 until rows.length()) {
            val row = rows.getJSONObject(i)
            features.put(feature(JSONObject().put("type", "Point").put("coordinates", coordinates(row)),
                JSONObject().put("name", row.optString("name"))))
        }
        return collection(features)
    }
    fun pins(response: JSONObject?): String {
        val rows = response?.optJSONArray("pins") ?: return collection(JSONArray())
        val features = JSONArray()
        for (i in 0 until rows.length()) {
            val row = rows.getJSONObject(i)
            val place = row.optJSONObject("place") ?: continue
            features.put(feature(JSONObject().put("type", "Point").put("coordinates", coordinates(place)),
                JSONObject().put("id",row.optString("id")).put("recruiting",row.optBoolean("recruiting"))))
        }
        return collection(features)
    }
    fun presence(response: JSONObject?, now: Instant): String {
        val groups = response?.optJSONArray("groups") ?: return collection(JSONArray())
        val features = JSONArray()
        for (i in 0 until groups.length()) {
            val group = groups.getJSONObject(i)
            val center = group.optJSONObject("center") ?: continue
            val members = group.optJSONArray("members") ?: JSONArray()
            val expiry = (0 until members.length()).mapNotNull { index ->
                runCatching { Instant.parse(members.getJSONObject(index).getString("expires_at")) }.getOrNull()
            }
            val opacity = PresencePolicy.groupOpacity(expiry, now)
            if (opacity <= 0) continue
            features.put(feature(JSONObject().put("type", "Point").put("coordinates", coordinates(center)),
                JSONObject().put("count", members.length()).put("opacity",opacity).put("radius", 14.0+6.0*sqrt(members.length().toDouble()))))
        }
        return collection(features)
    }
}
