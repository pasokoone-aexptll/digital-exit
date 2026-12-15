package sh.dreamcloud.exit

import android.graphics.Bitmap
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Rule
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.json.JSONObject
import sh.dreamcloud.exit.core.*
import java.io.ByteArrayOutputStream
import java.time.Instant
import java.util.UUID

/** Run with scripts/android-onboarding-local.py against only the local Supabase stack. */
class LocalOnboardingTest {
    @get:Rule val ui = createEmptyComposeRule()
    private fun await(tag:String) {
        ui.waitUntil(15000) { runCatching { ui.onAllNodesWithTag(tag,true).fetchSemanticsNodes().isNotEmpty() }.getOrDefault(false) }
    }
    @Test fun inviteThroughFullSetupWithLocalSupabase() {
        val assets = androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().context.assets
        assumeTrue(assets.list("")?.contains("onboarding.properties") == true)
        check(BuildConfig.SUPABASE_URL.trimEnd('/') == "http://10.0.2.2:56321")
        val inputs = java.util.Properties()
        assets.open("onboarding.properties").use { inputs.load(it) }
        val transport = Transport(BuildConfig.SUPABASE_URL, BuildConfig.SUPABASE_PUBLIC_KEY)
        val store = object : CredentialStore {
            private var value: Credentials? = null
            override fun read() = value
            override fun write(value: Credentials) { this.value = value }
            override fun remove() { value = null }
        }
        val auth = AuthSession(transport, store)
        auth.install(Credentials(inputs.getProperty("localTest.token"), "", Instant.now().epochSecond + 3600,
            UUID.fromString(inputs.getProperty("localTest.user")), UUID.fromString(inputs.getProperty("localTest.session")), false))
        val api = StreetClient(transport, auth)
        val router = AccountRouter(auth) { api }
        router.refresh()
        assertEquals("consent", router.destination)
        val policy = api.call("policy_get")
        api.call("consent_accept", JSONObject().put("age_band", "18_plus").put("guardian_declared", false)
            .put("terms_accepted", true).put("policy_version", policy.getString("version")))
        router.refresh(); assertEquals("invite_scan", router.destination)
        api.call("invite_accept", JSONObject().put("code", inputs.getProperty("localTest.invite")))
        AccountRouter(auth) { api }.also { it.refresh(); assertEquals("setup_name",it.destination) }
        router.refresh(); assertEquals("setup_name", router.destination)
        api.call("profile_save", JSONObject().put("name", "Android試験"))
        router.refresh(); assertEquals("setup_avatar", router.destination)
        val bitmap = Bitmap.createBitmap(4, 4, Bitmap.Config.ARGB_8888)
        val bytes = ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.JPEG, 90, it) }.toByteArray()
        val avatarPath = api.call("profile_get").getString("avatar_upload_path")
        transport.uploadJpeg("avatars", avatarPath, bytes, auth.authorize())
        api.call("profile_avatar_set", JSONObject().put("path", avatarPath))
        router.refresh(); assertEquals("setup_icon", router.destination)
        val prepared = api.call("street_icon_prepare")
        transport.uploadJpeg("street-icons", prepared.getString("upload_path"), bytes, auth.authorize())
        api.call("street_icon_publish", JSONObject().put("id", prepared.getString("id")))
        router.refresh(); assertEquals("active", router.account?.status)
        assertEquals("welcome_done", router.destination)
        val register=JSONObject().put("action","register").put("environment","fcm").put("token","local:"+UUID.randomUUID())
        assertTrue(api.call("push_registration",register).getBoolean("registered"))
        assertFalse(api.call("push_registration",JSONObject().put("action","remove")).getBoolean("registered"))
        val street=api.call("street_get").getString("id")
        val joined=java.util.concurrent.LinkedBlockingQueue<Boolean>()
        val realtime=RealtimeSignals(BuildConfig.SUPABASE_URL,BuildConfig.SUPABASE_PUBLIC_KEY,street,
            auth.current()!!.userId.toString(),{ auth.authorize() }) { event ->
            if(event==SignalEvent.Connected) joined.offer(true)
        }
        try {
            repeat(2) {
                realtime.start()
                val ready=joined.poll(18,java.util.concurrent.TimeUnit.SECONDS)
                assertEquals("cycle=$it phase="+realtime.phase,true,ready)
                assertTrue(realtime.connected())
                realtime.stop()
                assertFalse(realtime.connected())
            }
        } finally { realtime.close() }
        val context=InstrumentationRegistry.getInstrumentation().targetContext
        val persistent=KeystoreCredentials(context)
        check(persistent.read()==null)
        val session=auth.current()!!
        try {
            persistent.write(session)
            ActivityScenario.launch(MainActivity::class.java).use { scenario ->
                await("home.act.create_pin")
                scenario.recreate()
                await("home.act.create_pin")
                PushEvents.notification(context,TextCatalog.get("txt.push.pin_changed")).contentIntent.send()
                await("inbox.title")
            }
        } finally {
            if(persistent.read()?.sessionId==session.sessionId) persistent.remove()
            IntentStore(context,BuildConfig.SUPABASE_URL,session.sessionId).erase()
        }
        assertNull(java.net.ResponseCache.getDefault())
    }
}
