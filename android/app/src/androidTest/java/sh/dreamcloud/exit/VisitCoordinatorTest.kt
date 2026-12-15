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
    private var permitted = true
    private var notices = 0
    private var wrongWriter = false
    private var offlineClock = false
    private var modeStarted:java.util.concurrent.CountDownLatch?=null
    private var continueMode:java.util.concurrent.CountDownLatch?=null
    private var failMode = false
    private var hidden = false
    private var failExit = false
    private val observations = mutableListOf<JSONObject>()
    private var failOutside = false
    private val calls = mutableListOf<String>()
    private val api = object : StreetCalling {
        override fun call(operation: String, payload: JSONObject): JSONObject {
            calls.add(operation)
            return when (operation) {
                "time" -> if (offlineClock) throw ClientFailure("offline") else JSONObject().put("server_time", Instant.ofEpochMilli(wall).toString())
                "checkin_prepare_review" -> JSONObject().put("attempt_id", attemptId.toString())
                "checkin_commit" -> { active = true; JSONObject().put("visit", visit()) }
                "checkin_result" -> JSONObject().put("state", if (active) "succeeded" else "pending")
                "visit_get" -> JSONObject().put("visit", if (active) visit() else JSONObject.NULL)
                    .put("mode_version", 1).put("ghost_preference", hidden)
                "street_get" -> JSONObject().put("area_version", 1).put("area", JSONArray().apply {
                    for ((lat,lon) in listOf(35.999 to 139.832,35.999 to 139.835,36.001 to 139.835,36.001 to 139.832))
                        put(JSONObject().put("lat",lat).put("lon",lon))
                })
                "presence_mode_set" -> {
                    modeStarted?.countDown()
                    continueMode?.await(5,java.util.concurrent.TimeUnit.SECONDS)
                    if (failMode) throw ClientFailure("offline")
                    hidden = payload.getBoolean("ghost")
                    if (!hidden && active) assertTrue(payload.has("point"))
                    JSONObject().put("mode_version",2).put("ghost_preference",hidden)
                }
                "visit_observe" -> {
                    observations.add(payload)
                    if (wrongWriter) throw ApiFailure("wrong_writer")
                    if (failOutside && payload.optString("verdict") == "outside") throw ClientFailure("offline")
                    if (payload.optString("verdict") == "outside") { active = false; JSONObject().put("result","ended") }
                    else JSONObject().put("result","accepted")
                }
                "visit_end" -> { if (failExit) throw ClientFailure("offline"); active = false; JSONObject().put("ended",true) }
                "checkin_cancel" -> JSONObject().put("canceled",true)
                else -> throw AssertionError(operation)
            }
        }
    }
    private fun visit() = JSONObject().put("id",visitId.toString()).put("state","active")
        .put("is_writer",!wrongWriter).put("entered_at",start.toString()).put("expires_at",start.plusSeconds(10800).toString())
        .put("last_seq",0).put("ghost",false)
    private fun coordinator(): Pair<VisitCoordinator,IntentStore> {
        val store = IntentStore(InstrumentationRegistry.getInstrumentation().targetContext,"https://example.invalid",UUID.randomUUID())
        return VisitCoordinator(api,store,ServerClock({elapsed},{wall}), { permitted }, { notices++ }) to store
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
            assertEquals(1,notices)
            assertEquals("exit_pending",visit.state)
            assertEquals("outside",store.read().getJSONObject("exit").getString("reason"))
            failOutside=false
            visit.resume()
            assertEquals("not_joined",visit.state)
            assertFalse(store.read().has("exit"))
        } finally { store.erase() }
    }

    private fun restarted(store: IntentStore) = VisitCoordinator(api,store,ServerClock({elapsed},{wall}),{permitted},{notices++})
    private fun inside(visit: VisitCoordinator, sec: Long) {
        elapsed=1000+sec*1000; wall=start.plusSeconds(sec).toEpochMilli()
        visit.observe(LocationSample(GeoCoordinate(36.0,139.8333333),start.plusSeconds(sec),5.0),start.plusSeconds(sec))
    }
    @Test fun noPermissionOrClockRejectsEntry() {
        val (v,s) = coordinator()
        try {
            permitted = false
            try { v.enter("id"); fail() } catch (e:ClientFailure) { assertEquals("location_permission_required",e.reason) }
            assertTrue(calls.isEmpty())
            permitted = true; offlineClock = true
            try { v.enter("id"); fail() } catch (e:ClientFailure) { assertEquals("offline",e.reason) }
            assertTrue(calls.all { it=="time" })
            active = true
            try { v.resume(); fail() } catch (_:ClientFailure) {}
            inside(v,1)
            assertTrue(observations.isEmpty())
        } finally { s.erase() }
    }
    @Test fun deadlinesWithoutCallbacks() {
        val (v,s) = coordinator()
        try {
            v.enter(review=true)
            for ((seconds,state) in listOf(59L to "observing",60L to "no_location",10800L to "expired")) {
                wall=start.plusSeconds(seconds).toEpochMilli(); elapsed=1000+seconds*1000
                v.tick()
                assertEquals(state,v.state)
            }
        } finally { s.erase() }
    }
    @Test fun gridOnlyAndWrongWriterResumes() {
        val (v,s) = coordinator()
        try {
            v.enter(review=true); inside(v,1)
            val body = observations.single()
            assertFalse(body.toString().contains("lat")); assertFalse(body.toString().contains("lon"))
            val point = body.getJSONObject("point")
            assertEquals(5.0,point.getDouble("x"),0.001); assertEquals(5.0,point.getDouble("y"),0.001)
            wrongWriter=true; inside(v,181)
            assertEquals("other_device",v.state)
            assertEquals("visit_get",calls.last())
            inside(v,380); assertEquals(2,observations.size)
        } finally { s.erase() }
    }
    @Test fun pendingEntryModeAndExitSurviveRestart() {
        val (_,s)=coordinator()
        try {
            s.update { it.put("attempt",attemptId.toString()) }
            val v=restarted(s); v.resume()
            assertTrue(active); assertFalse(s.read().has("attempt"))
            failMode=true
            try { v.chooseMode(true); fail() } catch (_:ClientFailure) {}
            failMode=false
            val next=restarted(s); next.resume()
            assertTrue(next.ghost); assertFalse(s.read().has("mode"))
            next.chooseMode(false)
            assertTrue(next.ghost)
            inside(next,1); assertFalse(next.ghost)
            assertFalse(s.read().toString().contains("point"))
            failExit=true
            try { next.exit(); fail() } catch (_:ClientFailure) {}
            assertEquals("exit_pending",next.state)
            failExit=false
            val last=restarted(s); last.resume()
            assertEquals("not_joined",last.state)
            assertFalse(active)
        } finally { s.erase() }
    }
    @Test fun ghostPreferenceAndLastSelection() {
        val (v,s)=coordinator()
        try {
            v.chooseMode(true); assertTrue(hidden)
            v.enter(review=true); assertTrue(v.ghost)
            v.chooseMode(false); assertEquals("switching_to_public",v.state)
            v.chooseMode(true); inside(v,1)
            assertTrue(v.ghost); assertFalse(observations.single().has("point"))
            v.chooseMode(false); inside(v,2)
            assertFalse(hidden)
        } finally { s.erase() }
    }
    @Test fun queuedModeUsesLastDecisionAfterAcknowledgement() {
        val (v,s)=coordinator()
        val pool=java.util.concurrent.Executors.newFixedThreadPool(2)
        try {
            v.enter(review=true)
            modeStarted=java.util.concurrent.CountDownLatch(1)
            continueMode=java.util.concurrent.CountDownLatch(1)
            val first=pool.submit { v.chooseMode(true) }
            assertTrue(modeStarted!!.await(3,java.util.concurrent.TimeUnit.SECONDS))
            val second=pool.submit { v.chooseMode(false) }
            val deadline=System.nanoTime()+3000000000L
            while (s.read().optJSONObject("mode")?.optBoolean("ghost")!=false && System.nanoTime()<deadline) Thread.sleep(5)
            assertFalse(s.read().getJSONObject("mode").getBoolean("ghost"))
            assertEquals(1,calls.count {it=="presence_mode_set"})
            continueMode!!.countDown()
            first.get();second.get()
            assertEquals("switching_to_public",v.state)
            inside(v,1)
            assertEquals(2,calls.count {it=="presence_mode_set"})
            assertFalse(hidden)
        } finally {continueMode?.countDown();pool.shutdownNow();s.erase()}
    }
}
