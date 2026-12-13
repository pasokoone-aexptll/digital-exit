package sh.dreamcloud.exit

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import sh.dreamcloud.exit.core.MapFeatures
import java.time.Instant

class MapFeaturesTest {
    @Test fun areaClosesRingAndPresenceUsesNewestExpiryWithoutPersonData() {
        fun point(lat:Double,lon:Double)=JSONObject().put("lat",lat).put("lon",lon)
        val street=JSONObject().put("area",JSONArray().put(point(35.0,139.0)).put(point(35.1,139.0)).put(point(35.1,139.1)))
        val ring=JSONObject(MapFeatures.area(street)).getJSONArray("features").getJSONObject(0)
            .getJSONObject("geometry").getJSONArray("coordinates").getJSONArray(0)
        assertEquals(4,ring.length())
        assertEquals(ring.getJSONArray(0).toString(),ring.getJSONArray(3).toString())
        val now=Instant.parse("2026-12-13T00:00:00Z")
        val group=JSONObject().put("center",point(35.0,139.0)).put("members",JSONArray()
            .put(JSONObject().put("expires_at",now.plusSeconds(60).toString()).put("person_id","private"))
            .put(JSONObject().put("expires_at",now.plusSeconds(600).toString())))
        val result=MapFeatures.presence(JSONObject().put("groups",JSONArray().put(group)),now)
        assertFalse(result.contains("person_id"))
        val properties=JSONObject(result).getJSONArray("features").getJSONObject(0).getJSONObject("properties")
        assertEquals(2,properties.getInt("count"))
        assertEquals(1.0,properties.getDouble("opacity"),0.001)
    }
}
