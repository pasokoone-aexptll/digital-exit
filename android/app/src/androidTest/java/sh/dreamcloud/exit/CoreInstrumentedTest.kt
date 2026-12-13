package sh.dreamcloud.exit

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.Assume.assumeTrue
import org.junit.runner.RunWith
import sh.dreamcloud.exit.core.*
import java.time.Instant
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class CoreInstrumentedTest {
    @Test fun accountRoutesToFirstMissingStep() {
        fun access(status: String, missing: List<String> = emptyList(), consented: Boolean = false): AccountAccess {
            val array = org.json.JSONArray().apply { missing.forEach(::put) }
            return AccountAccess.parse(JSONObject().put("status", status).put("missing", array)
                .put("consented", consented).put("operator", false).put("review", false))
        }
        assertEquals("consent", access("unregistered").destination())
        assertEquals("invite_scan", access("unregistered", consented = true).destination())
        assertEquals("setup_name", access("setup_required", listOf("name", "avatar", "street_icon")).destination())
        assertEquals("setup_avatar", access("setup_required", listOf("avatar", "street_icon")).destination())
        assertEquals("setup_icon", access("setup_required", listOf("street_icon")).destination())
        assertEquals("home", access("active").destination())
        assertEquals("blocked_access", access("suspended").destination())
        assertFalse(access("unregistered").member)
        assertTrue(access("consent_required").member)
    }

    @Test fun offlineWriteKeepsPendingIdAndNeverRetriesByItself() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val store = IntentStore(context, "https://example.invalid", UUID.randomUUID())
        val id = UUID.randomUUID()
        val calls = mutableListOf<String>()
        var failExecute = true
        val api = object : StreetCalling {
            override fun call(operation: String, payload: JSONObject): JSONObject {
                calls.add(operation)
                return when (operation) {
                    "time" -> JSONObject().put("server_time", "2026-12-13T00:00:00Z")
                    "command_prepare" -> JSONObject().put("id", id.toString()).put("accept_until", "2030-01-01T00:00:00Z")
                    "command_execute" -> if (failExecute) throw ClientFailure("offline") else JSONObject().put("id", id.toString())
                    else -> throw AssertionError(operation)
                }
            }
        }
        val clock = ServerClock()
        clock.synchronize(api)
        val connection = ConnectionState()
        val client = CommandClient(api, store, clock, connection)
        val body = JSONObject().put("text", "same body")
        try { client.submit("chat_send", body); fail("offline expected") } catch (_: ClientFailure) {}
        connection.markOffline()
        val count = calls.size
        try { client.submit("chat_send", body); fail("offline expected") }
        catch (failure: ClientFailure) { assertEquals("offline", failure.reason) }
        assertEquals(count, calls.size)
        assertEquals("txt.common.offline_write", connection.writeMessageKey)
        connection.markOnline(); failExecute = false
        assertEquals(id.toString(), client.submit("chat_send", body).getString("id"))
        assertEquals(1, calls.count { it == "command_prepare" })
        assertEquals(0, store.read().getJSONArray("commands").length())
        store.erase()
    }

    @Test fun keystorePersistsOnlyOrdinarySession() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val store = KeystoreCredentials(context)
        store.remove()
        val credentials = Credentials("sample-access", "sample-refresh", 2000000000L, UUID.randomUUID(), UUID.randomUUID(), false)
        store.write(credentials)
        assertEquals(credentials, KeystoreCredentials(context).read())
        store.remove()
        assertNull(store.read())
        try { store.write(credentials.copy(review = true)); fail("review session must not persist") }
        catch (failure: ClientFailure) { assertEquals("storage", failure.reason) }
    }

    @Test fun localSupabaseRejectsUnauthenticatedStreetCall() {
        assumeTrue(BuildConfig.SUPABASE_URL.isNotBlank() && BuildConfig.SUPABASE_PUBLIC_KEY.isNotBlank())
        val transport = Transport(BuildConfig.SUPABASE_URL, BuildConfig.SUPABASE_PUBLIC_KEY)
        try {
            transport.request("rest/v1/rpc/street_api", JSONObject().put("operation", "time").put("payload", JSONObject()))
            fail("unauthenticated call must fail")
        } catch (failure: ApiFailure) { assertEquals("unauthorized", failure.word) }
    }

    @Test fun errorWordsRejectUnexpectedShapes() {
        assertEquals("posting_restricted", ApiFailure.fromResponse(400, JSONObject().put("message", "posting_restricted")).word)
        for (word in listOf("Missing", "space here", "あ", "a".repeat(61))) {
            assertEquals("request_failed", ApiFailure.fromResponse(400, JSONObject().put("message", word)).word)
        }
        assertEquals("unauthorized", ApiFailure.fromResponse(401, JSONObject().put("message", "whatever")).word)
    }

    @Test fun clockChoosesFastestAndRejectsWallDrift() {
        var tick = 1000L
        var wall = 100000L
        var sample = 0
        val clock = ServerClock({ tick }, { wall })
        val api = object : StreetCalling {
            override fun call(operation: String, payload: JSONObject): JSONObject {
                tick += listOf(1500L, 200L, 500L)[sample++]
                return JSONObject().put("server_time", "2026-12-13T00:00:00Z")
            }
        }
        clock.synchronize(api)
        assertEquals(Instant.parse("2026-12-13T00:00:00.600Z"), clock.now())
        tick += 1000; wall += 1000
        assertEquals(Instant.parse("2026-12-13T00:00:01.600Z"), clock.now())
        wall += 3000
        assertTrue(clock.needsSynchronization())
    }

    @Test fun intentPersistsCommandButRejectsObservedLocation() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val store = IntentStore(context, "https://example.invalid", UUID.randomUUID())
        val id = UUID.randomUUID()
        store.update { it.put("attempt", id.toString()) }
        assertEquals(id.toString(), store.read().getString("attempt"))
        assertEquals(1, store.nextObservation(id))
        try {
            store.update { it.put("lat", 36.0) }
            fail("raw location must not be stored")
        } catch (failure: ClientFailure) { assertEquals("storage", failure.reason) }
        assertFalse(store.read().has("lat"))
        store.erase()
    }

    @Test fun restoreOnlyChecksStatus() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val store = IntentStore(context, "https://example.invalid", UUID.randomUUID())
        val id = UUID.randomUUID()
        store.update {
            it.put("commands", org.json.JSONArray().put(JSONObject().put("id", id.toString()).put("kind", "chat_send")
                .put("body", JSONObject().put("text", "example")).put("accept_until", "2026-12-13T01:00:00Z")))
        }
        val calls = mutableListOf<String>()
        val api = object : StreetCalling {
            override fun call(operation: String, payload: JSONObject): JSONObject {
                calls.add(operation)
                return JSONObject().put("completed", true).put("result", JSONObject())
            }
        }
        CommandClient(api, store, ServerClock()).restore()
        assertEquals(listOf("command_status"), calls)
        assertEquals(0, store.read().getJSONArray("commands").length())
        store.erase()
    }
}
