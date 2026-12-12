package sh.dreamcloud.exit

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import sh.dreamcloud.exit.core.*
import java.time.Instant

class HomePinsTest {
    @Test fun eachPinHasOneSectionAndExpiredPinsDisappear() {
        val now = Instant.parse("2026-12-13T00:00:00Z")
        val response = JSONObject().put("pins", JSONArray().apply {
            for ((state, recruiting) in listOf("host" to true, "none" to true, "none" to false, "planned" to true))
                put(JSONObject().put("my_state", state).put("recruiting", recruiting)
                    .put("created_at", "2026-12-12T00:00:00Z").put("expires_at", "2026-12-14T00:00:00Z"))
            put(JSONObject().put("my_state", "host").put("recruiting", true)
                .put("expires_at", "2026-12-12T00:00:00Z"))
        })
        assertEquals(4, HomeSection.entries.sumOf { HomePins.rows(response, it, now).size })
        assertEquals(1, HomePins.rows(response, HomeSection.MINE, now).size)
        assertEquals(1, HomePins.rows(response, HomeSection.JOINED, now).size)
    }
}
