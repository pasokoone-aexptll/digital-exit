package sh.dreamcloud.exit

import android.graphics.Bitmap
import android.media.ExifInterface
import android.net.Uri
import androidx.test.platform.app.InstrumentationRegistry
import org.json.JSONObject
import org.junit.Test
import org.junit.Assert.*
import sh.dreamcloud.exit.core.*
import java.time.Instant
import java.util.UUID

class RecoveryTest {
    private val context=InstrumentationRegistry.getInstrumentation().targetContext
    @Test fun stripsGpsBeforeUpload() {
        val file=java.io.File.createTempFile("exif",".jpg",context.cacheDir)
        try {
            file.outputStream().use { Bitmap.createBitmap(100,80,Bitmap.Config.ARGB_8888).compress(Bitmap.CompressFormat.JPEG,90,it) }
            ExifInterface(file.path).apply {
                setAttribute(ExifInterface.TAG_GPS_LATITUDE,"36/1,0/1,0/1")
                setAttribute(ExifInterface.TAG_GPS_LONGITUDE,"139/1,0/1,0/1")
                setAttribute(ExifInterface.TAG_GPS_LATITUDE_REF,"N")
                setAttribute(ExifInterface.TAG_GPS_LONGITUDE_REF,"E")
                saveAttributes()
            }
            assertTrue(ExifInterface(file.path).getLatLong(FloatArray(2)))
            val clean=ExifInterface(photoBytes(context,Uri.fromFile(file)).inputStream())
            assertFalse(clean.getLatLong(FloatArray(2)))
            assertNull(clean.getAttribute(ExifInterface.TAG_GPS_LATITUDE))
            assertNull(clean.getAttribute(ExifInterface.TAG_GPS_LONGITUDE))
        } finally { file.delete() }
    }
    @Test fun emailChangeRequiresBothAndRestoresPending() {
        var current="a@example.invalid"
        var pending=""
        val verified=mutableListOf<String>()
        fun form() = EmailChange({ JSONObject().put("email",current).put("new_email",pending) },
            { pending=it; verified.clear() }, { email,_ ->
                verified.add(email)
                if (verified==listOf(current,pending)) { current=pending; pending="" }
            })
        val first=form(); first.load(); first.begin(); first.target="b@example.invalid"; first.submit("")
        first.submit("123456"); assertEquals("code_new",first.step)
        val second=form(); second.load(); assertEquals("pending",second.step)
        second.cancel(); assertEquals("a@example.invalid",current)
        second.load(); second.begin(); assertEquals("new_email",second.step)
        assertEquals("b@example.invalid",second.target)
        second.submit(""); second.submit("123456"); assertEquals("a@example.invalid",current)
        second.submit("654321"); assertEquals("done",second.step); assertEquals("b@example.invalid",current)
    }
    @Test fun expiredCommandIsReplacedOnlyWhenPressed() {
        val store=IntentStore(context,"local",UUID.randomUUID())
        val old=UUID.randomUUID().toString()
        val next=UUID.randomUUID().toString()
        val body=JSONObject().put("body","test")
        val now=Instant.now()
        val calls=mutableListOf<String>()
        val api=object:StreetCalling {
            override fun call(operation:String,payload:JSONObject):JSONObject {
                calls.add(operation)
                return when(operation) {
                    "time" -> JSONObject().put("server_time",now.toString())
                    "command_status" -> JSONObject().put("completed",false).put("expired",true)
                    "command_prepare" -> JSONObject().put("id",next).put("accept_until",now.plusSeconds(60))
                    "command_execute" -> payload
                    else -> error(operation)
                }
            }
        }
        try {
            val clock=ServerClock(); clock.synchronize(api)
            val client=CommandClient(api,store,clock)
            fun expired() = store.update { it.getJSONArray("commands").put(JSONObject().put("kind","chat_send")
                .put("id",old).put("body",body).put("accept_until",now.minusSeconds(1))) }
            expired(); calls.clear(); client.restore()
            assertEquals(listOf("command_status"),calls)
            assertEquals(0,store.read().getJSONArray("commands").length())
            expired(); calls.clear()
            assertEquals(next,client.submit("chat_send",body).getString("id"))
            assertEquals(listOf("command_status","command_prepare","command_execute"),calls)
        } finally { store.erase() }
    }
    @Test fun logoutFailureRetainsSessionAndIntent() {
        val session=UUID.randomUUID()
        val store=IntentStore(context,"local",session)
        store.update { it.put("marker",true) }
        var signedIn=true
        val api=object:StreetCalling {
            override fun call(operation:String,payload:JSONObject):JSONObject {
                assertEquals("push_registration",operation); assertEquals("remove",payload.getString("action"))
                return JSONObject()
            }
        }
        try {
            completeLogout(api,null,store,{throw ClientFailure("offline")},{signedIn=false})
            fail()
        } catch(e:ClientFailure){ assertEquals("offline",e.reason) }
        assertTrue(signedIn);assertTrue(store.read().getBoolean("marker"))
        completeLogout(api,null,store,{},{signedIn=false})
        assertFalse(signedIn)
        assertFalse(IntentStore(context,"local",session).read().has("marker"))
    }

    @Test fun locateOnlyUsesRecentSamplesAndTimesOut() {
        assertFalse(freshFix(15001));assertTrue(freshFix(15000));assertFalse(freshFix(-1))
        kotlinx.coroutines.runBlocking {
            assertNull(locateOnce({kotlinx.coroutines.delay(250);android.location.Location("fixture")},10))
            assertEquals("fixture",locateOnce({android.location.Location("fixture")})!!.provider)
        }
    }
    @Test fun registeredNoticeMatchesDestination() {
        for ((status,destination) in mapOf("active" to "home","consent_required" to "consent",
                "setup_required" to "setup_avatar","suspended" to "blocked_access","withdrawn" to "blocked_access")) {
            val account=AccountAccess(status,listOf("avatar"),false,false,false)
            assertEquals(destination,account.destination())
            assertTrue(account.showRegisteredNotice(true));assertFalse(account.showRegisteredNotice(false))
        }
        assertFalse(AccountAccess("unregistered",emptyList(),false,false,false).showRegisteredNotice(true))
    }
    @Test fun encodedInviteRoundTrips() {
        val input="ABCDEF0123456789"
        val bitmap=inviteBitmap(input)
        val pixels=IntArray(bitmap.width*bitmap.height)
        bitmap.getPixels(pixels,0,bitmap.width,0,0,bitmap.width,bitmap.height)
        val source=com.google.zxing.RGBLuminanceSource(bitmap.width,bitmap.height,pixels)
        val result=com.google.zxing.qrcode.QRCodeReader().decode(com.google.zxing.BinaryBitmap(com.google.zxing.common.HybridBinarizer(source)))
        assertEquals(input,result.text)
    }
    @Test fun networkErrorsAndCacheDoNotRetainSecrets() {
        val body=JSONObject().put("email","private@example.invalid").put("lat",36).put("body","private message")
        val marker=UUID.randomUUID().toString()
        try { Transport("http://127.0.0.1:1","local").request("test?private="+marker,body,marker);fail() }
        catch(failure:ClientFailure) { assertEquals("offline",failure.message);assertNull(failure.cause) }
        assertNull(java.net.ResponseCache.getDefault())
    }
    @Test fun feedbackAndPushDestinations() {
        assertEquals("inbox",PushEvents.route("inbox","map"))
        assertEquals("inbox",PushEvents.route("inbox","home"))
        assertEquals("blocked_access",PushEvents.route("inbox","blocked_access"))
        assertEquals("map",PushEvents.route(null,"map"))
        val effects=mutableListOf<Int>()
        val view=object:android.view.View(context) {
            override fun performHapticFeedback(feedbackConstant:Int):Boolean { effects.add(feedbackConstant);return true }
        }
        for(event in Feedback.entries) feedback(view,event)
        assertEquals(android.view.HapticFeedbackConstants.CLOCK_TICK,effects.first())
        assertEquals(3,effects.size);assertEquals(effects[1],effects[2]);assertNotEquals(effects[0],effects[1])
    }
    @Test fun pushPermissionRevocationAndForegroundPresentation() {
        assertFalse(PushEvents.shouldAsk("setup_icon",false,true))
        assertTrue(PushEvents.shouldAsk("home",false,true))
        assertFalse(PushEvents.shouldAsk("home",true,true))
        assertFalse(PushEvents.shouldAsk("home",false,false))
        val calls=mutableListOf<String>()
        val api=object:StreetCalling {
            override fun call(operation:String,payload:JSONObject):JSONObject {
                calls+=operation+"/"+payload.getString("action")
                return JSONObject()
            }
        }
        PushEvents.reconcile(api,true){calls+="register"}
        PushEvents.reconcile(api,false){fail()}
        assertEquals(listOf("register","push_registration/remove"),calls)
        assertNull(PushEvents.mapToast("mention"))
        assertEquals("txt.map.pin_changed",PushEvents.mapToast("pin_changed"))
        val notification=PushEvents.notification(context,TextCatalog.get("txt.push.pin_changed"))
        assertNotNull(notification.contentIntent)
        val channel=context.getSystemService(android.app.NotificationManager::class.java).getNotificationChannel(notification.channelId)
        assertEquals(android.app.NotificationManager.IMPORTANCE_HIGH,channel.importance)
        assertNotNull(channel.sound)
        val destination=PushEvents.destination(context)
        assertEquals(MainActivity::class.java.name,destination.component?.className)
        assertEquals("inbox",PushEvents.route(destination.getStringExtra("destination"),"home"))
    }
}
