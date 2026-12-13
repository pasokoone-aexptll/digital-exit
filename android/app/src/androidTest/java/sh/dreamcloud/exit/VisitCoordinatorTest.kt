package sh.dreamcloud.exit

import androidx.test.platform.app.InstrumentationRegistry
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import sh.dreamcloud.exit.core.*
import java.time.Instant
import java.util.UUID

class VisitCoordinatorTest {
    private val start = Instant.parse("2026-12-13T00:00:00Z")
    private val visitId = UUID.randomUUID()
    private val attemptId = UUID.randomUUID()
    private var elapsed = 1000L
    private var wall = start.toEpochMilli()
    private var active = false
    private var failOutside = false
    private val calls = mutableListOf<String>()
    private val api = object : StreetCalling {
        override fun call(operation: String, payload: JSONObject): JSONObject {
            calls.add(operation)
            return when (operation) {
                "time" -> JSONObject().put("server_time", start.toString())
                "checkin_prepare_review" -> JSONObject().put("attempt_id", attemptId.toString())
                "checkin_commit" -> { active = true; JSONObject().put("visit", visit()) }
                "checkin_result" -> JSONObject().put("state", if (active) "succeeded" else "pending")
                "visit_get" -> JSONObject().put("visit", if (active) visit() else JSONObject.NULL)
                    .put("mode_version", 1).put("ghost_preference", false)
                "street_get" -> JSONObject().put("area_version", 1).put("area", JSONArray().apply {
                    for ((lat,lon) in listOf(35.999 to 139.832,35.999 to 139.835,36.001 to 139.835,36.001 to 139.832))
                        put(JSONObject().put("lat",lat).put("lon",lon))
                })
                "visit_observe" -> {
                    if (failOutside && payload.optString("verdict") == "outside") throw ClientFailure("offline")
                    if (payload.optString("verdict") == "outside") { active = false; JSONObject().put("result","ended") }
                    else JSONObject().put("result","accepted")
                }
                "visit_end" -> { active = false; JSONObject().put("ended",true) }
                "checkin_cancel" -> JSONObject().put("canceled",true)
                else -> throw AssertionError(operation)
            }
        }
    }
    private fun visit() = JSONObject().put("id",visitId.toString()).put("state","active")
        .put("is_writer",true).put("entered_at",start.toString()).put("expires_at",start.plusSeconds(10800).toString())
        .put("last_seq",0).put("ghost",false)
    private fun coordinator(): Pair<VisitCoordinator,IntentStore> {
        val store = IntentStore(InstrumentationRegistry.getInstrumentation().targetContext,"https://example.invalid",UUID.randomUUID())
        return VisitCoordinator(api,store,ServerClock({elapsed},{wall})) to store
    }
    @Test fun reviewEntryPersistsVisitAndExitClearsIt() {
        val (visit,store) = coordinator()
        try {
            visit.enter(review=true)
            assertEquals("observing",visit.state)
            assertEquals(visitId.toString(),store.read().getString("visit"))
            assertFalse(store.read().has("attempt"))
            visit.exit()
            assertEquals("not_joined",visit.state)
            assertFalse(store.read().has("visit"))
            assertEquals(1,calls.count { it=="visit_end" })
        } finally { store.erase() }
    }
    @Test fun offlineOutsidePersistsExitAndResumeSendsIt() {
        val (visit,store) = coordinator()
        try {
            visit.enter(review=true)
            failOutside=true
            fun outside(seconds:Long) {
                elapsed=1000+seconds*1000;wall=start.plusSeconds(seconds).toEpochMilli()
                visit.observe(LocationSample(GeoCoordinate(36.01,139.84),start.plusSeconds(seconds),1.0),start.plusSeconds(seconds))
            }
            outside(1)
            try { outside(32); fail("offline expected") } catch (failure:ClientFailure) { assertEquals("offline",failure.reason) }
            assertEquals("exit_pending",visit.state)
            assertEquals("outside",store.read().getJSONObject("exit").getString("reason"))
            failOutside=false
            visit.resume()
            assertEquals("not_joined",visit.state)
            assertFalse(store.read().has("exit"))
        } finally { store.erase() }
    }
}
