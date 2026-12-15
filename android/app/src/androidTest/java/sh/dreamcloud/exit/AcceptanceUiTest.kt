package sh.dreamcloud.exit

import android.os.SystemClock
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.platform.app.InstrumentationRegistry
import org.json.JSONArray
import org.json.JSONObject
import org.junit.*
import org.junit.Assert.*
import sh.dreamcloud.exit.core.*
import java.time.Instant
import java.util.UUID

class AcceptanceUiTest {
    @get:Rule val ui = createComposeRule()
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val record = IntentStore(context,"local",UUID.randomUUID())
    private val pin = JSONObject().put("id","one").put("body","sample").put("my_state","none")
        .put("recruiting",true).put("expires_at",Instant.now().plusSeconds(900).toString())
    private val calls = java.util.concurrent.CopyOnWriteArrayList<String>()
    @Volatile private var command: JSONObject? = null
    @Volatile private var offline=false
    @Volatile private var gate:java.util.concurrent.CountDownLatch?=null
    private val api = object : StreetCalling {
        override fun call(operation:String,payload:JSONObject):JSONObject {
            calls.add(operation)
            gate?.await(5,java.util.concurrent.TimeUnit.SECONDS)
            if (offline) throw ClientFailure("offline")
            return when(operation) {
                "time" -> JSONObject().put("server_time",Instant.now().toString())
                "invite_list" -> JSONObject().put("remaining",1).put("current",JSONObject().put("id","invite")
                    .put("code","ABCDEF0123456789").put("expires_at",Instant.now().plusSeconds(3600)))
                "block_list" -> JSONObject().put("people",JSONArray().put(JSONObject().put("id","other").put("name","Ada")))
                "pin_list" -> JSONObject().put("pins",JSONArray().put(pin))
                "presence_get" -> JSONObject().put("count",7).put("groups",JSONArray())
                "street_get" -> JSONObject().put("id","street")
                "chat_list" -> JSONObject().put("messages",JSONArray().put(JSONObject().put("body","hello")))
                "member_search" -> JSONObject().put("people",JSONArray().put(JSONObject().put("name","Ada").put("id","person")))
                "command_prepare" -> JSONObject().put("id",UUID.randomUUID().toString()).put("accept_until",Instant.now().plusSeconds(60))
                "command_execute" -> { command = payload.getJSONObject("body"); pin }
                else -> JSONObject()
            }
        }
    }
    private val session=VisitCoordinator(api,record,ServerClock())
    private val app = AccountApp(context,api,record,session)
    @After fun clean() { app.close(); record.erase() }
    private fun show(screen:String) {
        app.screen = screen
        ui.setContent { AccountScreen(app) }
    }
    private fun tag(value:String) = ui.onNodeWithTag(value)
    private fun await(value:String) {
        ui.waitUntil(8000) { ui.onAllNodesWithTag(value, useUnmergedTree=true).fetchSemanticsNodes().isNotEmpty() }
    }
    @Test fun consentBlocksUnder13() {
        app.agreed=true
        show("consent")
        tag("consent.age.act.under13").performClick()
        tag("consent.age.st.under13").assertExists()
        tag("consent.act.next").assertIsNotEnabled()
        tag("consent.age.act.18_plus").performClick()
        tag("consent.act.next").assertIsEnabled()
    }
    @Test fun resendStaysUnavailableUntilDeadline() {
        app.sentAt = SystemClock.elapsedRealtime()
        show("auth_code")
        tag("auth_code.act.resend").assertDoesNotExist()
        tag("auth_code.resend_wait").assertExists()
        ui.runOnIdle { app.sentAt -= AuthCodeTimer.RESEND_MILLIS }
        await("auth_code.act.resend")
        tag("auth_code.act.resend").assertIsEnabled()
    }
    @Test fun joinAppearsOnlyAfterCommand() {
        show("home")
        await("home.pins.row.body")
        ui.onNodeWithText("sample").performScrollTo().performClick()
        tag("pin_joined.title").assertDoesNotExist()
        tag("pin.act.main.st.join").performClick()
        await("pin_joined.title")
        tag("pin_joined.message").assertIsDisplayed()
        assertEquals("join",command!!.getString("action"))
    }
    @Test fun mapWithoutVisitMentionsAndOfflineSnapshot() {
        show("map")
        await("map.chat.messages.row.body")
        tag("map.street_count").assertTextEquals("7")
        assertEquals("one",app.mapPins!!.getJSONArray("pins").getJSONObject(0).getString("id"))
        assertNotNull(app.mapPresence)
        assertFalse(calls.any { it.startsWith("checkin") })
        tag("map.chat.act.input").performTextInput("@")
        await("map.chat.mention_candidates")
        ui.onNodeWithText("Ada").performClick()
        tag("map.chat.act.send").performClick()
        ui.waitUntil(5000) { command != null }
        assertEquals("person",command!!.getJSONArray("mentions").getString(0))
        ui.waitForIdle()
        offline=true
        kotlinx.coroutines.runBlocking { app.refreshMap() }
        await("map.toast")
        ui.onNodeWithTag("map.chat.messages.row.body",useUnmergedTree=true).assertTextEquals("hello")
        tag("map.street_count").assertTextEquals("7")
    }
    @Test fun networkFailureAndCancelExit() {
        app.visitState="observing"
        show("map")
        tag("map.act.entry_switch").performClick()
        ui.onNode(hasText(TextCatalog.get("txt.common.cancel")) and hasAnyAncestor(isDialog())).performClick()
        assertEquals("observing",app.visitState)
        assertFalse("visit_end" in calls)
        offline=true
        kotlinx.coroutines.runBlocking { app.enterVisit("DX1-ABCDEFGHIJKLMNOP") }
        assertFalse("checkin_commit" in calls)
        tag("entry.st.network_failed").assertExists()
        tag("entry.act.close").performClick()
        tag("entry.st.network_failed").assertDoesNotExist()
    }
    @Test fun tabsAreNamedAndNavigate() {
        show("home")
        for(name in listOf("map","settings","inbox","home")) {
            ui.onNodeWithContentDescription(TextCatalog.get("txt.tab."+name)).assertHasClickAction().performClick()
            ui.waitUntil(4000){app.screen==name}
        }
        tag("home.act.create_pin").assertTextEquals(TextCatalog.get("txt.pin.create_title"))
    }
    @Test fun cancelDeleteBlockLogoutAndRevoke() {
        show("settings")
        fun cancel(){
            ui.onNode(hasText(TextCatalog.get("txt.common.cancel")) and hasAnyAncestor(isDialog())).performClick()
            ui.waitForIdle()
        }
        tag("settings.act.logout").performScrollTo().performClick();cancel()
        ui.runOnIdle {app.screen="withdraw"}
        tag("withdraw.act.confirm").performScrollTo().performClick();cancel()
        ui.runOnIdle {app.screen="blocks"}
        await("blocks.list.row.act.unblock")
        tag("blocks.list.row.act.unblock").performScrollTo().performClick();cancel()
        tag("blocks.act.search").performTextInput("Ada")
        await("blocks.results.row.act.block")
        tag("blocks.results.row.act.block").performScrollTo().performClick();cancel()
        ui.runOnIdle {app.screen="invite"}
        await("invite.qr")
        ui.onNodeWithText(TextCatalog.get("txt.invite.revoke")).performScrollTo().performClick();cancel()
        assertFalse(calls.any { it in setOf("push_registration","withdraw_prepare","block_set","invite_revoke") })
    }
    @Test fun offlineLogoutKeepsPage() {
        offline=true
        show("account")
        ui.waitForIdle()
        kotlinx.coroutines.runBlocking { app.logout() }
        assertEquals("account",app.screen)
        assertEquals("txt.common.offline_write",app.error)
    }
    @Test fun readsRenderLoadingEmptyUnavailableAndOffline() {
        gate=java.util.concurrent.CountDownLatch(1)
        show("inbox")
        ui.waitUntil(4000){app.reading}
        assertTrue(app.reading)
        gate!!.countDown()
        await("inbox.st.empty")
        ui.waitUntil(4000){!app.reading}
        offline=true
        kotlinx.coroutines.runBlocking {app.refreshNotifications()}
        assertEquals("st.offline",app.readState)
        tag("cmp.toast").assertTextEquals(TextCatalog.get("txt.common.offline_read"))
        ui.runOnIdle {app.screen="home"}
        await("home.st.error")
        assertEquals("st.error",app.readState)
        tag("home.st.error").assertTextEquals(TextCatalog.get("txt.common.failed"))
        offline=false
        tag("cmp.toast.act.retry").performScrollTo().performClick()
        await("home.pins.row.body")
    }
    @Test fun manualExitImmediatelyDisplaysOffWhileOffline() {
        val id=UUID.randomUUID().toString()
        record.update { it.put("visit",id) }
        app.visitState="observing"
        show("map")
        await("map.street_count")
        offline=true
        tag("map.act.entry_switch").performClick()
        ui.onNode(hasText(TextCatalog.get("txt.exit.confirm")) and hasAnyAncestor(isDialog())).performClick()
        await("map.act.entry_switch.st.off")
        ui.waitUntil(5000) {app.visitState=="exit_pending"}
        assertEquals("manual",record.read().getJSONObject("exit").getString("reason"))
        offline=false
        kotlinx.coroutines.runBlocking { app.resumeVisit() }
        assertEquals("not_joined",app.visitState)
        assertFalse(record.read().has("exit"))
        assertEquals(2,calls.count {it=="visit_end"})
    }
}
