package sh.dreamcloud.exit

import android.os.Bundle
import android.content.Intent
import android.app.Activity
import android.os.SystemClock
import android.net.Uri
import androidx.compose.ui.graphics.asImageBitmap
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.location.Location
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import android.Manifest
import android.content.pm.PackageManager
import androidx.core.content.ContextCompat
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.time.Instant
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import sh.dreamcloud.exit.core.*

class MainActivity : ComponentActivity() {
    private var requestedScreen by mutableStateOf<String?>(null)
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestedScreen = intent.getStringExtra("destination")
        if (FirebaseApp.getApps(this).none { it.name == FirebaseApp.DEFAULT_APP_NAME } && BuildConfig.FCM_APP_ID.isNotBlank() && BuildConfig.FCM_API_KEY.isNotBlank() &&
            BuildConfig.FCM_PROJECT_ID.isNotBlank() && BuildConfig.FCM_SENDER_ID.isNotBlank()) {
            FirebaseApp.initializeApp(this, FirebaseOptions.Builder().setApplicationId(BuildConfig.FCM_APP_ID)
                .setApiKey(BuildConfig.FCM_API_KEY).setProjectId(BuildConfig.FCM_PROJECT_ID)
                .setGcmSenderId(BuildConfig.FCM_SENDER_ID).build())
        }
        setContent {
            val app = remember { AccountApp(this) }
            LaunchedEffect(Unit) { app.refresh() }
            val owner = LocalLifecycleOwner.current
            DisposableEffect(owner, app) {
                val observer = LifecycleEventObserver { _, event ->
                    when (event) {
                        Lifecycle.Event.ON_RESUME -> app.foreground(true)
                        Lifecycle.Event.ON_PAUSE -> app.foreground(false)
                        else -> Unit
                    }
                }
                owner.lifecycle.addObserver(observer)
                onDispose { owner.lifecycle.removeObserver(observer); app.close() }
            }
            LaunchedEffect(requestedScreen, app.screen) {
                if (requestedScreen == "inbox" && PushEvents.route(requestedScreen,app.screen) == "inbox") { app.screen = "inbox"; requestedScreen = null }
            }
            MaterialTheme { Surface { AccountScreen(app) } }
        }
    }
    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); requestedScreen = intent.getStringExtra("destination") }
}

internal class AccountApp(private val context: android.content.Context,
    backend: StreetCalling? = null, initialStore: IntentStore? = null, private val sessionVisit: VisitCoordinator? = null) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val transport = if (BuildConfig.SUPABASE_URL.isNotBlank() && BuildConfig.SUPABASE_PUBLIC_KEY.isNotBlank())
        Transport(BuildConfig.SUPABASE_URL, BuildConfig.SUPABASE_PUBLIC_KEY) else null
    private val auth = transport?.let { AuthSession(it, KeystoreCredentials(context)) }
    private val api = backend ?: if (transport != null && auth != null) StreetClient(transport, auth) else null
    private val router = if (auth != null && api != null) AccountRouter(auth) { api } else null
    private val mapRepository = api?.let(::MapRepository)
    private var page by mutableStateOf("launch")
    var screen:String
        get()=page
        set(value) {
            if (page!=value) { readState=null; error=null; page=value }
        }
    var error by mutableStateOf<String?>(null)
    var busy by mutableStateOf(false)
    var creating by mutableStateOf(false)
    var email by mutableStateOf("")
    var code by mutableStateOf("")
    var password by mutableStateOf("")
    var sentAt by mutableLongStateOf(0L)
    var sentEmail by mutableStateOf("")
    var verified by mutableStateOf(false)
    var inviteAccepted by mutableStateOf(false)
    var registeredNotice by mutableStateOf(false)
    var policy by mutableStateOf<JSONObject?>(null)
    var age by mutableStateOf("")
    var guardian by mutableStateOf(false)
    var agreed by mutableStateOf(false)
    var name by mutableStateOf("")
    var blocked by mutableStateOf("")
    var mapCount by mutableStateOf<String?>(null)
    var mapStreet by mutableStateOf<JSONObject?>(null)
    var mapPresence by mutableStateOf<JSONObject?>(null)
    var mapPins by mutableStateOf<JSONObject?>(null)
    val hiddenImages get()=router?.account?.hiddenImages.orEmpty()
    var hasOlder by mutableStateOf(false)
    suspend fun olderMessages() {
        val oldest=mapMessages.firstOrNull() ?: return
        val before=JSONObject().put("id",oldest.getString("id")).put("created_at",oldest.getString("created_at"))
        val page=readData("chat_list",JSONObject().put("before",before)) ?: return
        mapMessages=(page.people("messages").asReversed()+mapMessages).distinctBy { it.getString("id") }
        hasOlder=page.optBoolean("has_more")
    }
    var mapMessages by mutableStateOf<List<JSONObject>>(emptyList())
    var mapStateKey by mutableStateOf<String?>(null)
    var homePins by mutableStateOf<JSONObject?>(null)
    var inviteRemaining by mutableStateOf<Int?>(null)
    var notifications by mutableStateOf<List<JSONObject>>(emptyList())
    var profile by mutableStateOf<JSONObject?>(null)
    var operator by mutableStateOf(false)
    private var foreground = true
    private var signals: RealtimeSignals? = null
    private var signalSession: java.util.UUID? = null
    private var visitCoordinator: VisitCoordinator? = null
    private var visitSession: java.util.UUID? = null
    private var visitIntent: IntentStore? = initialStore
    private var locationStarted = false
    var visitState by mutableStateOf("not_joined")
    var hidden by mutableStateOf(false)
    private fun canLocate() = listOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
        .any { ContextCompat.checkSelfPermission(context,it) == PackageManager.PERMISSION_GRANTED }
    private fun notifyOutside() {
        val manager = context.getSystemService(android.app.NotificationManager::class.java)
        val title = TextCatalog.get("txt.exit.notification")
        manager.createNotificationChannel(android.app.NotificationChannel("outside", title, android.app.NotificationManager.IMPORTANCE_HIGH))
        if (android.os.Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(context,Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED)
            manager.notify(41, android.app.Notification.Builder(context,"outside").setSmallIcon(android.R.drawable.ic_dialog_info)
                .setContentText(title).setAutoCancel(true).build())
    }
    suspend fun changeMode(value: Boolean) {
        val coordinator = ensureVisit() ?: return
        hidden = value
        visitState=if(value) "switching_to_ghost" else "switching_to_public"
        try { withContext(Dispatchers.IO) { coordinator.chooseMode(value) } }
        catch (_: Exception) { error = "txt.common.offline_write" }
        visitState = coordinator.state
    }
    private fun monitor(coordinator: VisitCoordinator) {
        scope.launch {
            var seconds = 0
            var delaySeconds = 5
            while (visitCoordinator === coordinator) {
                kotlinx.coroutines.delay(1000)
                if (visitCoordinator !== coordinator) break
                try {
                    withContext(Dispatchers.IO) {
                        if(coordinator.state in setOf("offline","exit_pending")) {
                            if(++seconds >= delaySeconds) {
                                seconds=0
                                delaySeconds=(delaySeconds*2).coerceAtMost(30)
                                coordinator.resume()
                                delaySeconds=5
                            }
                        }
                        else coordinator.tick()
                    }
                    if (visitCoordinator !== coordinator) break
                    visitState = coordinator.state
                    if (visitState == "expired") stopLocation()
                    else if (foreground) startLocation()
                } catch (_: Exception) { }
            }
        }
    }
    val reviewAccount get() = router?.account?.review == true
    private fun ensureVisit(): VisitCoordinator? {
        sessionVisit?.let { return it }
        val credentials = auth?.current() ?: return null
        if (visitCoordinator == null || visitSession != credentials.sessionId) {
            VisitLocationEvents.listener = null
            val intent = IntentStore(context, BuildConfig.SUPABASE_URL, credentials.sessionId)
            visitIntent = intent; visitSession = credentials.sessionId
            visitCoordinator = VisitCoordinator(api ?: return null, intent, ServerClock(), ::canLocate, ::notifyOutside).also(::monitor)
        }
        return visitCoordinator
    }
    private fun locationReceived(location: Location) {
        val coordinator = visitCoordinator ?: return
        scope.launch {
            try {
                withContext(Dispatchers.IO) {
                    coordinator.observe(LocationSample(GeoCoordinate(location.latitude, location.longitude),
                        Instant.ofEpochMilli(location.time), location.accuracy.toDouble()))
                }
            } catch (_: Exception) { }
            visitState = coordinator.state
            if (visitState !in setOf("observing", "ghost", "no_location", "switching_to_public")) stopLocation()
        }
    }
    private fun startLocation() {
        if (locationStarted || reviewAccount || visitState !in setOf("observing", "ghost", "no_location", "switching_to_public")) return
        if (!canLocate()) { visitState="location_permission_lost"; return }
        VisitLocationEvents.listener = ::locationReceived
        try { ContextCompat.startForegroundService(context, Intent(context, VisitLocationService::class.java)); locationStarted = true }
        catch (_: Exception) { visitState = "location_permission_lost" }
    }
    private fun stopLocation() {
        locationStarted = false
        VisitLocationEvents.listener = null
        context.stopService(Intent(context, VisitLocationService::class.java))
    }
    suspend fun resumeVisit() {
        val coordinator = ensureVisit() ?: return
        try { withContext(Dispatchers.IO) { coordinator.resume() }; hidden = coordinator.ghost; visitState = coordinator.state; startLocation() }
        catch (_: Exception) { visitState = "offline" }
    }
    suspend fun enterVisit(stickerId: String? = null) {
        val coordinator = ensureVisit() ?: return
        try {
            withContext(Dispatchers.IO) {
                coordinator.enter(stickerId, reviewAccount)
                if (reviewAccount && coordinator.state == "observing") {
                    val now = Instant.now()
                    coordinator.area?.reviewCoordinate()?.let { point -> coordinator.observe(LocationSample(point, now, 5.0), now) }
                }
            }
            visitState = coordinator.state; startLocation()
        } catch (failure: Exception) {
            visitState = coordinator.state
            error = when ((failure as? ClientFailure)?.reason) {
                "offline" -> "txt.entry.network_failed"
                "location_permission_required" -> "txt.entry.location_denied"
                else -> "txt.entry.nfc_failed"
            }
        }
    }
    suspend fun exitVisit(reason: String = "manual") {
        val coordinator = ensureVisit() ?: return
        stopLocation(); visitState = "exiting"
        try { withContext(Dispatchers.IO) { coordinator.exit(reason) }; visitState = coordinator.state }
        catch (_: Exception) { visitState = "exit_pending"; error = "txt.common.offline_write" }
    }
    fun foreground(active: Boolean) {
        foreground = active
        if (active) scope.launch {
            startSignals()
            syncPush()
        } else signals?.stop()
    }
    fun close() { stopLocation(); signals?.close(); signals = null; scope.cancel() }
    private suspend fun startSignals() {
        if (!foreground || router?.account?.status != "active") return
        val credentials = auth?.current() ?: return
        if (signals == null || signalSession != credentials.sessionId) {
            signals?.close(); signals = null; signalSession = credentials.sessionId
            val streetId = runCatching { withContext(Dispatchers.IO) { api!!.call("street_get").getString("id") } }.getOrNull() ?: return
            if (!foreground || auth.current()?.sessionId != credentials.sessionId) return
            signals = RealtimeSignals(BuildConfig.SUPABASE_URL, BuildConfig.SUPABASE_PUBLIC_KEY,
                streetId, credentials.userId.toString(), { auth!!.authorize() }) { event ->
                scope.launch {
                    when (event) {
                        SignalEvent.Connected -> {
                            if (screen == "map") refreshMap()
                            if (screen == "inbox") refreshNotifications()
                            if (screen == "home") refreshHome()
                        }
                        SignalEvent.Disconnected -> { if (screen == "map") mapStateKey = "st.offline" }
                        is SignalEvent.Changed -> when (event.kind) {
                            SignalKind.PIN, SignalKind.CHAT -> if (screen == "map") refreshMap(event.kind.name.lowercase())
                            SignalKind.NOTIFICATION -> if (screen == "inbox") refreshNotifications()
                            SignalKind.ACCOUNT -> refresh()
                            SignalKind.VISIBILITY -> if (screen == "map") refreshMap()
                        }
                    }
                }
            }
        }
        if (foreground) signals?.start()
    }
    private val loaded=mutableSetOf<String>()
    private var reads by mutableIntStateOf(0)
    val reading get()=reads>0
    var readState by mutableStateOf<String?>(null)
    suspend fun readData(operation:String,payload:JSONObject=JSONObject()):JSONObject? {
        reads++
        return try {
            val result = withContext(Dispatchers.IO) { api!!.call(operation,payload) }
            loaded.add(operation)
            readState=null
            result
        } catch (ex:kotlinx.coroutines.CancellationException) { throw ex }
        catch (ex:Exception) {
            readState=if(ex is ClientFailure && ex.reason=="offline" && operation in loaded) "st.offline" else "st.error"
            null
        } finally { reads-- }
    }
    suspend fun perform(operation:String,payload:JSONObject) = run {
        if(operation in setOf("sticker_create","invite_create","pin_edit")) submit(operation,payload)
        else api!!.call(operation,payload)
    }
    suspend fun reportLocked(operation:String,payload:JSONObject) {
        check(operator && operation=="op_sticker_step")
        api!!.call(operation,payload)
    }
    suspend fun refreshHome() {
        readData("pin_list")?.let { homePins=it } ?: return
        readData("invite_list")?.let { inviteRemaining=it.optInt("remaining") }
    }
    suspend fun refreshNotifications() {
        val rows=readData("notification_list")?.optJSONArray("items") ?: return
        notifications=(0 until rows.length()).map(rows::getJSONObject)
    }
    fun submit(kind: String, body: JSONObject): JSONObject {
        val store = visitIntent ?: throw ClientFailure("stale_session")
        val clock = ServerClock()
        clock.synchronize(api!!)
        return CommandClient(api,store,clock).submit(kind,body)
    }
    suspend fun search(query: String, purpose: String = "mention"): List<JSONObject> = withContext(Dispatchers.IO) {
        val rows = api!!.call("member_search",JSONObject().put("query",query).put("for",purpose)).getJSONArray("people")
        (0 until rows.length()).map(rows::getJSONObject)
    }
    suspend fun sendChat(draft: ChatDraft) = run { submit("chat_send",draft.payload()) }
    suspend fun savePin(kind: String, data: JSONObject) = run { submit(kind,data) }
    suspend fun attend(id: String, action: String) = run {
        submit("pin_attend",JSONObject().put("id",id).put("action",action))
    }
    suspend fun acknowledge(id: String) {
        if (run { api!!.call("notification_ack",JSONObject().put("id",id)) }) refreshNotifications()
    }
    suspend fun refreshProfile() { readData("profile_get")?.let { profile=it } }
    private suspend fun syncPush() {
        if (router?.account?.status!="active" || FirebaseApp.getApps(context).isEmpty()) return
        val enabled=context.getSystemService(android.app.NotificationManager::class.java).areNotificationsEnabled()
        withContext(Dispatchers.IO) {
            runCatching {
                PushEvents.reconcile(api!!,enabled) {
                    FirebaseMessaging.getInstance().token.addOnSuccessListener { token -> scope.launch { registerPush(token) } }
                }
            }
        }
    }
    suspend fun registerPush(token: String) {
        if (router?.account?.status!="active" || !context.getSystemService(android.app.NotificationManager::class.java).areNotificationsEnabled()) return
        withContext(Dispatchers.IO) {
            runCatching { api!!.call("push_registration", JSONObject().put("action","register").put("environment","fcm").put("token",token)) }
        }
    }
    suspend fun refreshMap(signal: String? = null) {
        if (mapStreet==null) mapStateKey="st.loading"
        val repository = mapRepository ?: return
        withContext(Dispatchers.IO) { repository.refresh(true, SystemClock.elapsedRealtime(), signal) }
        mapStreet = repository.street
        mapPresence = repository.presence
        mapPins = repository.pins
        mapCount = repository.presence?.optInt("count")?.toString()
        if(repository.stateKey==null && signal!="pin") {
            mapMessages = repository.messagesOldestFirst()
            hasOlder = repository.chat?.optBoolean("has_more")==true
        }
        mapStateKey = repository.stateKey
    }
    private fun networkAvailable() = context.getSystemService(android.net.ConnectivityManager::class.java).activeNetwork!=null
    private suspend fun run(block: () -> Unit): Boolean {
        if (busy) return false
        if(!networkAvailable()) { error="txt.common.offline_write";return false }
        busy = true; error = null
        return try { withContext(Dispatchers.IO) { block() }; true }
        catch (failure: Exception) {
            error = when {
                failure is ApiFailure && failure.word=="rate_limited" -> "txt.common.rate_limited"
                failure is ApiFailure && failure.word in setOf("daily_limit","active_limit","recruit_limit") -> "txt.err." + failure.word
                failure is ApiFailure && failure.word == "posting_restricted" -> "txt.common.restricted"
                failure is ApiFailure && failure.word=="invalid_input" && screen in setOf("setup_name","profile") -> "txt.profile.name_invalid"
                failure is ApiFailure && failure.word == "name_taken" -> "txt.profile.name_taken"
                failure is ApiFailure && failure.word == "version_conflict" -> "txt.err.version_conflict"
                failure is ClientFailure && failure.reason == "offline" -> "txt.common.offline_write"
                else -> "txt.common.failed"
            }; false
        } finally { busy = false }
    }
    suspend fun refresh() {
        if (router == null) { screen = "welcome"; return }
        withContext(Dispatchers.IO) { router.refresh() }
        screen = router.destination
        operator = router.account?.operator == true
        if (router.account?.status != "active") { signals?.close(); signals = null; signalSession = null }
        else {
            startSignals(); syncPush(); resumeVisit()
            val record = visitIntent
            if (record != null) withContext(Dispatchers.IO) {
                try { CommandClient(api!!,record,ServerClock()).restore() } catch (_: Exception) { }
            }
        }
        blocked = router.account?.status ?: ""
        if (router.stateKey != null) error = "txt.common.offline_read"
        if (screen == "consent") run { policy = api!!.call("policy_get") }
    }
    fun choose(create: Boolean) { creating = create; registeredNotice = false; screen = "auth_email"; error = null }
    suspend fun sendCode() {
        if (AuthCodeTimer.remainingSeconds(sentAt, SystemClock.elapsedRealtime()) > 0) {
            if (email == sentEmail) screen = "auth_code" else error = "txt.common.rate_limited"
            return
        }
        if (run { (auth ?: throw ClientFailure("invalid_configuration")).sendCode(email) }) {
            sentAt = SystemClock.elapsedRealtime(); sentEmail = email; code = ""; screen = "auth_code"
        }
    }
    suspend fun verify() {
        if (code.length != 6) return
        if (run { (auth ?: throw ClientFailure("invalid_configuration")).login(email, code) }) {
            verified=true; email = ""; code = ""; refresh(); verified=false
            registeredNotice = router?.account?.showRegisteredNotice(creating) == true
            creating = false
        }
    }
    suspend fun review() {
        if (run { (auth ?: throw ClientFailure("invalid_configuration")).loginReview(email, password) }) { email = ""; password = ""; refresh() }
    }
    suspend fun consent() {
        if (!agreed || (age != "18_plus" && !(age == "13_17" && guardian))) return
        val version = policy?.optString("version") ?: return
        if (run { api!!.call("consent_accept", JSONObject().put("age_band", age).put("guardian_declared", guardian)
            .put("terms_accepted", true).put("policy_version", version)) }) refresh()
    }
    suspend fun decline() {
        if (router?.account?.member == true) { screen = "withdraw"; return }
        if (run { api!!.call("consent_decline"); auth!!.clear() }) refresh()
    }
    suspend fun saveName() {
        if (name.trim().codePointCount(0, name.trim().length) !in 1..10) { error = "txt.profile.name_invalid"; return }
        if (run { api!!.call("profile_save", JSONObject().put("name", name)) }) refresh()
    }
    suspend fun scan(code: String) {
        if (!Regex("[A-Z0-9]{16}").matches(code)) { error = "txt.invite.not_invite"; return }
        inviteAccepted=false; screen = "invite_checking"
        if (run { api!!.call("invite_accept", JSONObject().put("code", code)) }) { inviteAccepted=true; refresh() }
        else { error = "txt.invite.failed" }
    }
    suspend fun photo(bucket:String,path:String):Bitmap? = withContext(Dispatchers.IO) {
        runCatching { transport!!.image(bucket,path,auth!!.authorize()) }.getOrNull()
    }
    suspend fun uploadPhoto(uri: Uri, avatar: Boolean) {
        if (run {
            val bytes = photoBytes(context,uri)
            val prepared = api!!.call(if (avatar) "profile_get" else "street_icon_prepare")
            val path = prepared.getString(if (avatar) "avatar_upload_path" else "upload_path")
            transport!!.uploadJpeg(if (avatar) "avatars" else "street-icons", path, bytes, auth!!.authorize())
            api.call(if (avatar) "profile_avatar_set" else "street_icon_publish",
                if (avatar) JSONObject().put("path", path) else JSONObject().put("id", prepared.getString("id")))
        }) refresh() else if (error=="txt.common.failed") error="txt.profile.upload_failed"
    }
    val emailChange = auth?.let { EmailChange(it::user, it::changeEmail, it::verifyEmailChange) }
    suspend fun loadEmail() { run { emailChange?.load() } }
    suspend fun confirmEmail(value:String) = run { emailChange!!.submit(value) }
    suspend fun logout() {
        if (run {
            val coordinator=ensureVisit()
            completeLogout(api!!,coordinator,visitIntent,{ auth!!.serverLogout() },{ auth!!.clear() })
        }) { stopLocation(); visitCoordinator = null; visitSession = null; refresh() }
    }
    suspend fun withdraw() {
        if (run { val ticket = api!!.call("withdraw_prepare").getString("ticket")
            api.call("withdraw_confirm", JSONObject().put("ticket", ticket)); auth!!.clear() }) refresh()
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable internal fun AccountScreen(app: AccountApp) {
    val scope = rememberCoroutineScope()
    val contextForPush = LocalContext.current
    val flags=remember { contextForPush.getSharedPreferences("notice_flags",0) }
    var pushAsked by remember { mutableStateOf(flags.getBoolean("asked",false)) }
    LaunchedEffect(app.screen) {
        if(app.screen=="map") PushEvents.changes.collect { key ->
            android.widget.Toast.makeText(contextForPush,TextCatalog.get(key),android.widget.Toast.LENGTH_SHORT).show()
        }
    }
    val pushPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted && FirebaseApp.getApps(contextForPush).isNotEmpty()) {
            FirebaseMessaging.getInstance().token.addOnSuccessListener { token -> scope.launch { app.registerPush(token) } }
        }
    }
    LaunchedEffect(app.screen) {
        if (PushEvents.shouldAsk(app.screen,pushAsked,FirebaseApp.getApps(contextForPush).isNotEmpty())) {
            pushAsked = true
            flags.edit().putBoolean("asked",true).apply()
            if (android.os.Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(contextForPush, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED)
                FirebaseMessaging.getInstance().token.addOnSuccessListener { token -> scope.launch { app.registerPush(token) } }
            else pushPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }
    val view = androidx.compose.ui.platform.LocalView.current
    var editing by remember { mutableStateOf<JSONObject?>(null) }
    var focus by remember { mutableStateOf<Location?>(null) }
    var locating by remember { mutableStateOf(false) }
    fun locate() {
        locating = true
        scope.launch {
            try {
                val fix = locateOnce({ currentFix(contextForPush) })
                if (fix != null) focus = fix else app.error = "txt.map.locate_failed"
            } finally { locating = false }
        }
    }
    val locatePermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { result ->
        if (result.values.any { it }) locate() else app.error = "txt.map.locate_failed"
    }
    editing?.let { pin ->
        PinEditor(app,pin) { saved ->
            editing = null
            if (saved) scope.launch { if (app.screen == "map") app.refreshMap("pin") else app.refreshHome() }
        }
    }
    var selectedPin by remember { mutableStateOf<JSONObject?>(null) }
    var joined by remember { mutableStateOf(false) }
    var person by remember { mutableStateOf<JSONObject?>(null) }
    var target by remember { mutableStateOf<ReportTarget?>(null) }
    if(person!=null || target!=null) SafetySheet(app,person,target,{person=null; target=null}){target=it}
    selectedPin?.let { pin ->
        fun dismiss() { if (joined) { joined = false } else selectedPin = null }
        ModalBottomSheet(onDismissRequest = { dismiss() },sheetState=rememberModalBottomSheetState(skipPartiallyExpanded=true)) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(20.dp)) {
                if (joined) {
                    KText("pin_joined.title","txt.pin.joined_title")
                    KText("pin_joined.message","txt.pin.joined_message")
                    KButton("pin_joined.act.close","txt.common.close") { dismiss() }
                    Photo(app,"pin_joined.host_avatar","avatars",pin.optJSONObject("host")?.optString("avatar_path"))
                    Text("✓",Modifier.testTag("pin_joined.check"))
                    if(app.readState!=null) KText("pin_joined.st.unknown","txt.pin.joined_unknown")
                } else if(runCatching { !Instant.parse(pin.getString("expires_at")).isAfter(Instant.now()) }.getOrDefault(false)) {
                    KText("pin.st.gone","txt.pin.gone")
                } else {
                    PinDetails(app,pin){ person=it }
                    Text(pin.optString("body"), Modifier.testTag("pin.body"))
                    val state = pin.optString("my_state")
                    Column(Modifier.testTag("pin.act.main")) {
                    if(app.busy) CircularProgressIndicator(Modifier.testTag("pin.act.main.st.working"))
                    if (state == "host") {
                        KButton("pin.act.main.st.edit","txt.pin.edit") { editing = pin; selectedPin = null }
                    } else {
                        if (pin.optBoolean("recruiting")) {
                            val actions = when (state) {
                                "planned" -> listOf("arrive","cancel")
                                "arrived" -> listOf("leave")
                                else -> listOf("join")
                            }
                            val full = state=="none" && !pin.isNull("capacity") &&
                                1+pin.sizeAt("arrived")+pin.sizeAt("planned")>=pin.optInt("capacity")
                            if(full) KText("pin.act.main.st.full","txt.pin.full")
                            else for (action in actions) KButton(when(action) {
                                "join" -> "pin.act.main.st.join"
                                "cancel" -> "pin.act.cancel"
                                "leave" -> "pin.act.main.st.leave"
                                else -> "pin.act.main.st.arrive"
                            },"txt.pin.$action",!app.busy) {
                                scope.launch {
                                    if (app.attend(pin.getString("id"),action)) {
                                        joined = action == "join"
                                        selectedPin = if (joined) JSONObject(pin.toString()).put("my_state","planned") else null
                                        if (app.screen=="map") app.refreshMap("pin") else app.refreshHome()
                                    }
                                }
                            }
                        } else Text(pin.optString("expires_at"),Modifier.testTag("pin.act.main.st.none"))
                        KButton("pin.act.more","txt.report.report") { target=ReportTarget("pin",pin.getString("id"),pin.optString("body")) }
                    }
                    }
                    KButton("pin.act.close","txt.common.close") { dismiss() }
                }
                app.error?.let { KText("pin.st.error",it) }
            }
        }
    }
    if (app.screen == "map") {
        var nfcOpen by remember { mutableStateOf(false) }
        var reviewOpen by remember { mutableStateOf(false) }
        var exitOpen by remember { mutableStateOf(false) }
        fun permissionGranted() { if (app.reviewAccount) reviewOpen = true else nfcOpen = true }
        val locationPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { grants ->
            if (grants.values.any { it }) permissionGranted() else app.error = "txt.entry.location_denied"
        }
        val keyboard=WindowInsets.ime.getBottom(androidx.compose.ui.platform.LocalDensity.current)>0
        Column(Modifier.fillMaxSize().imePadding().then(if(keyboard) Modifier.testTag("map.st.keyboard") else Modifier)) {
            Box(Modifier.weight(1f).fillMaxWidth()) { MapSurface(app.mapStreet, app.mapPresence, app.mapPins, focus, onPin = {
                feedback(view,Feedback.PIN); selectedPin = it
            })
                Text(TextCatalog.get("txt.tab.map"),Modifier.align(Alignment.TopStart).testTag("map.logo"))
                if(app.mapStreet?.isNull("area")==true) Box(Modifier.align(Alignment.Center)){ KText("map.st.area_unpublished","txt.map.area_unpublished") }
                Row(Modifier.align(Alignment.TopEnd)) {
                    KButton("map.act.create_pin","txt.pin.create") { editing = JSONObject() }
                    KButton("map.act.locate_me","txt.home.locate",!locating) {
                        locatePermission.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION,Manifest.permission.ACCESS_COARSE_LOCATION))
                    }
                } }
            MapItems(app,{ selectedPin=it },{target=it})
            ModePicker(app, "map.ghost_toggle")
            if(app.hiddenImages.isNotEmpty()) {
                KText("map.hidden_image_notice","txt.icon.hidden_notice")
                KButton("map.act.replace_image","txt.icon.replace"){app.screen=if("avatar" in app.hiddenImages) "profile" else "street_icon"}
            }
            if(app.mapCount==null) Text("—",Modifier.testTag("map.street_count.st.unknown"))
            else Text(app.mapCount!!,Modifier.testTag("map.street_count"))
            Box(Modifier.testTag(when(app.visitState) {
                "exiting","switching_to_public","switching_to_ghost" -> "map.act.entry_switch.st.working"
                "observing","ghost","no_location" -> "map.act.entry_switch.st.on"
                else -> "map.act.entry_switch.st.off"
            })) {
            KButton("map.act.entry_switch", if (app.visitState in setOf("observing", "ghost", "no_location", "switching_to_public")) "txt.exit.confirm" else "txt.entry.review_enter") {
                if (app.visitState in setOf("observing", "ghost", "no_location", "switching_to_public")) exitOpen = true
                else if (ContextCompat.checkSelfPermission(contextForPush, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
                    ContextCompat.checkSelfPermission(contextForPush, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED) permissionGranted()
                else locationPermission.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION))
            }
            }
            KText(when(app.visitState) {
                "observing","no_location","location_permission_lost"->"map.st.observing"
                "ghost","switching_to_public"->"map.st.ghost"
                "other_device"->"map.st.other_device"
                "offline"->"map.st.offline"
                else->"map.st.not_joined"
            }, if (app.visitState == "location_permission_lost") "txt.state.location_lost" else "txt.state.${app.visitState}")
            var draft by remember { mutableStateOf(ChatDraft()) }
            var suggestions by remember { mutableStateOf(emptyList<JSONObject>()) }
            LaunchedEffect(draft.query) {
                suggestions = emptyList()
                val query = draft.query ?: return@LaunchedEffect
                kotlinx.coroutines.delay(180)
                try { suggestions = app.search(query) }
                catch (_: kotlinx.coroutines.CancellationException) { return@LaunchedEffect }
                catch (_: Exception) { app.error = "txt.common.offline_read" }
            }
            KText("map.chat.title","txt.chat.title")
            Messages(app,{person=it},{target=it})
            if(draft.people.isNotEmpty()) Text(draft.people.values.joinToString(),Modifier.testTag("map.chat.mention_selected"))
            if(app.busy) CircularProgressIndicator(Modifier.testTag("map.chat.st.sending"))
            when(app.error){
                "txt.chat.mention_limit" -> KText("map.chat.st.mention_limit","txt.chat.mention_limit")
                "txt.common.restricted" -> KText("map.chat.st.restricted","txt.common.restricted")
                "txt.common.offline_write","txt.common.failed" -> KText("map.chat.st.send_failed",app.error!!)
            }
            if (suggestions.isNotEmpty()) androidx.compose.foundation.lazy.LazyRow(Modifier.testTag("map.chat.mention_candidates")) {
                items(suggestions.size) { index ->
                    val person = suggestions[index]
                    TextButton(onClick = {
                        val next = draft.select(person.getString("id"),person.getString("name"))
                        if (next == draft) app.error = "txt.chat.mention_limit" else draft = next
                    }) { Text(person.getString("name")) }
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                OutlinedTextField(draft.text, { draft = draft.edit(it) }, Modifier.weight(1f).testTag("map.chat.act.input"),
                    enabled = !app.busy, maxLines = 3, placeholder = { Text(TextCatalog.get("txt.chat.input_placeholder")) })
                KButton("map.chat.act.send","txt.chat.send",!app.busy && draft.text.isNotBlank() && draft.text.codePointCount(0,draft.text.length) <= 500) {
                    scope.launch { if (app.sendChat(draft)) { draft = ChatDraft(); app.refreshMap("chat") } }
                }
            }
            when(app.mapStateKey) {
                "st.offline" -> KText("map.toast", "txt.common.offline_read")
                "st.error" -> KText("map.toast","txt.common.failed")
                "st.loading" -> CircularProgressIndicator()
            }
            app.error?.let { key ->
                if (key.startsWith("txt.entry.")) AlertDialog(onDismissRequest = { app.error = null },
                    title = { KText(when(key) {
                        "txt.entry.network_failed" -> "entry.st.network_failed"
                        "txt.entry.location_denied" -> "entry.st.location_denied"
                        else -> "entry.st.nfc_failed"
                    },key) },
                    confirmButton = { if(key=="txt.entry.location_denied") KButton("entry.act.open_settings","txt.common.open_settings"){
                        contextForPush.startActivity(Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:"+contextForPush.packageName)))
                    } else KButton("entry.act.retry","txt.common.retry") {
                        app.error = null
                        locationPermission.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION))
                    } },
                    dismissButton = { KButton("entry.act.close","txt.common.cancel") { app.error = null } })
                else if (key=="txt.map.locate_failed") KText("map.act.locate_me.st.failed",key) else KText("cmp.toast", key)
            }
            if(!keyboard) Tabs(app)
        }
        if (nfcOpen) {
            DisposableEffect(nfcOpen) {
                val started = SystemClock.elapsedRealtime()
                val reader = StickerReader(contextForPush as Activity) { identifier ->
                    if (identifier == null) { app.error = "txt.entry.nfc_failed"; nfcOpen = false }
                    else scope.launch {
                        app.enterVisit(identifier)
                        if (app.visitState in setOf("observing","ghost")) feedback(view,Feedback.ENTERED)
                        val wait = 3000L - (SystemClock.elapsedRealtime() - started)
                        if (wait > 0) kotlinx.coroutines.delay(wait)
                        nfcOpen = false
                    }
                }
                if (!reader.start()) { app.error = "txt.entry.nfc_failed"; nfcOpen = false }
                onDispose { reader.stop() }
            }
            ModalBottomSheet(onDismissRequest = { nfcOpen = false }) { if (app.visitState in setOf("observing","ghost")) KText("entry.st.success","txt.entry.success") else KText("entry.st.reading", "txt.entry.nfc_prompt") }
        }
        if (reviewOpen) AlertDialog(onDismissRequest = { reviewOpen = false },
            title = { KText("entry.st.review","txt.entry.review_note") },
            confirmButton = { TextButton(onClick = { reviewOpen = false; scope.launch { app.enterVisit(); if (app.visitState in setOf("observing","ghost")) feedback(view,Feedback.ENTERED) } }, Modifier.testTag("entry.act.review_enter")) { Text(TextCatalog.get("txt.entry.review_enter")) } },
            dismissButton = { TextButton(onClick = { reviewOpen = false }, Modifier.testTag("entry.act.close")) { Text(TextCatalog.get("txt.common.cancel")) } })
        if (exitOpen) AlertDialog(modifier=Modifier.testTag("cmp.confirm_dialog"),onDismissRequest = { exitOpen = false },
            title = { Text(TextCatalog.get("txt.exit.title")) },
            text = { Text(TextCatalog.get("txt.exit.detail")) },
            confirmButton = { TextButton(onClick = { exitOpen = false; scope.launch { app.exitVisit() } }) { Text(TextCatalog.get("txt.exit.confirm")) } },
            dismissButton = { TextButton(onClick = { exitOpen = false }) { Text(TextCatalog.get("txt.common.cancel")) } })
        LaunchedEffect(app.screen) {
            while (app.screen == "map") { app.refreshMap(); kotlinx.coroutines.delay(30000) }
        }
        return
    }
    val context = contextForPush
    var cameraOpen by remember { mutableStateOf(false) }
    val cameraPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        cameraOpen = granted
        if (!granted) app.error = "txt.invite.camera_denied"
    }
    var chosen by remember(app.screen) { mutableStateOf<Uri?>(null) }
    var crop by remember(app.screen) { mutableStateOf(false) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri!=null && app.screen in setOf("setup_avatar","setup_icon")) { chosen=uri; crop=false }
        else if (uri!=null) scope.launch { app.uploadPhoto(uri, app.screen=="profile") }
    }
    var dialog by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize()) {
    Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        when (app.screen) {
            "launch" -> {
                CircularProgressIndicator(Modifier.testTag("launch.st.playing"))
                if (app.error=="txt.common.offline_read") KText("launch.st.offline","txt.common.offline_read")
                if (app.error == "txt.common.offline_read") KButton("launch.act.retry", "txt.common.retry") { scope.launch { app.refresh() } }
            }
            "welcome" -> {
                Box(Modifier.testTag("launch.st.done")) { KText("welcome.title", "txt.auth.welcome_title") }
                KButton("welcome.act.create", "txt.auth.create_account") { app.choose(true) }
                KButton("welcome.act.login", "txt.auth.have_account") { app.choose(false) }
                KText("welcome.note", "txt.auth.invite_required")
                KButton("welcome.act.review_entry", "txt.auth.review_entry") { app.screen = "review_login" }
            }
            "auth_email" -> {
                KText("auth_email.title", if (app.creating) "txt.auth.email_title_create" else "txt.auth.email_title_login")
                OutlinedTextField(app.email, { app.email = it }, label = { Text(TextCatalog.get("txt.auth.email_placeholder")) }, modifier = Modifier.testTag("auth_email.act.email"))
                if (app.busy) KText("auth_email.st.sending","txt.auth.sending")
                app.error?.let { KText("auth_email.error",it) }
                KButton("auth_email.act.send", "txt.auth.touch_to_send") { scope.launch { app.sendCode() } }
                KButton("auth_email.act.back", "txt.common.back") { app.screen = "welcome" }
            }
            "auth_code" -> {
                var tick by remember(app.sentAt) { mutableLongStateOf(SystemClock.elapsedRealtime()) }
                LaunchedEffect(app.sentAt) {
                    while (app.screen == "auth_code") { tick = SystemClock.elapsedRealtime(); kotlinx.coroutines.delay(1000) }
                }
                if(app.busy) KText("auth_code.st.verifying","txt.auth.verifying")
                if(app.verified) KText("auth_code.st.verified","txt.auth.verified")
                app.error?.let { KText("auth_code.error",it) }
                Text(TextCatalog.get("txt.auth.code_sent",mapOf("桁" to "6")),Modifier.testTag("auth_code.sent"))
                OutlinedTextField(app.code, { app.code = it.filter { char -> char in '0'..'9' }.take(6); if (app.code.length == 6) scope.launch { app.verify() } }, modifier = Modifier.testTag("auth_code.act.code"))
                val remaining = AuthCodeTimer.remainingSeconds(app.sentAt, tick)
                if (remaining > 0) Text(TextCatalog.get("txt.auth.resend_wait",mapOf("秒" to remaining.toString())),Modifier.testTag("auth_code.resend_wait"))
                else KButton("auth_code.act.resend", "txt.auth.resend") { scope.launch { app.sendCode() } }
                KButton("auth_code.act.change_email", "txt.auth.change_email") { app.screen = "auth_email" }
            }
            "review_login" -> {
                KText("review_login.note", "txt.auth.review_note")
                OutlinedTextField(app.email, { app.email = it }, modifier = Modifier.testTag("review_login.act.email"))
                OutlinedTextField(app.password, { app.password = it }, visualTransformation = PasswordVisualTransformation(), modifier = Modifier.testTag("review_login.act.password"))
                KButton("review_login.act.login", "txt.auth.login") { scope.launch { app.review() } }
            }
            "consent" -> {
                KText("consent.title", "txt.consent.title")
                for ((age, tag, key) in listOf(Triple("under13", "consent.age.act.under13", "txt.consent.age_under13"),
                    Triple("13_17", "consent.age.act.13_17", "txt.consent.age_13_17"), Triple("18_plus", "consent.age.act.18_plus", "txt.consent.age_18_plus"))) {
                    KButton(tag, key) { app.age = age; app.guardian = false }
                }
                if (app.age == "under13") KText("consent.age.st.under13", "txt.consent.under13_blocked")
                if (app.age == "13_17") Row(Modifier.testTag("consent.guardian.act.check")) { Checkbox(app.guardian, { app.guardian = it }); Text(TextCatalog.get("txt.consent.guardian")) }
                Links(app,false)
                KText("consent.age_private", "txt.consent.age_private")
                KText("consent.meetup_notice", "txt.consent.meetup_notice")
                Row(Modifier.testTag("consent.act.agree_switch")) { Checkbox(app.agreed, { app.agreed = it }); Text(TextCatalog.get("txt.consent.agree_label")) }
                KButton("consent.act.next", "txt.consent.next", app.agreed && (app.age == "18_plus" || (app.age == "13_17" && app.guardian))) { scope.launch { app.consent() } }
                if(app.busy) KText("consent.st.saving","txt.common.saving")
                KButton("consent.act.logout","txt.common.logout"){dialog="logout"}
                KButton("consent.act.decline", "txt.consent.decline_unregistered") { scope.launch { app.decline() } }
            }
            "setup_name" -> {
                KText("setup_name.title", "txt.setup.name_title")
                OutlinedTextField(app.name, { app.name = it }, modifier = Modifier.testTag("setup_name.act.name"))
                if(app.error=="txt.profile.name_taken") KText("setup_name.st.taken","txt.profile.name_taken")
                if(app.error=="txt.profile.name_invalid") KText("setup_name.st.invalid","txt.profile.name_invalid")
                KButton("setup_name.act.logout","txt.common.logout"){dialog="logout"}
                KButton("setup_name.act.withdraw","txt.account.delete"){app.screen="withdraw"}
                KButton("setup_name.act.next", "txt.common.next") { scope.launch { app.saveName() } }
            }
            "setup_avatar", "setup_icon" -> {
                val avatar=app.screen=="setup_avatar"
                KText(if(avatar)"setup_avatar.title" else "setup_icon.title",if(avatar)"txt.setup.avatar_title" else "txt.setup.icon_title")
                KText(if(avatar)"setup_avatar.note" else "setup_icon.note",if(avatar)"txt.profile.avatar_note" else "txt.icon.pool_note")
                KButton(if(avatar)"setup_avatar.act.pick" else "setup_icon.act.pick","txt.profile.pick_photo") {
                    picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                }
                chosen?.let { uri ->
                    val preview by produceState<Bitmap?>(null,uri,crop) {
                        value=withContext(Dispatchers.IO) { runCatching {
                            val bytes=photoBytes(context,uri)
                            android.graphics.BitmapFactory.decodeByteArray(bytes,0,bytes.size)
                        }.getOrNull() }
                    }
                    preview?.let { picture ->
                        androidx.compose.foundation.Image(picture.asImageBitmap(),TextCatalog.get("txt.profile.change_photo"),
                            Modifier.size(if(crop) 260.dp else 140.dp).testTag(if(avatar)"setup_avatar.preview" else "setup_icon.preview"))
                        if(avatar) KButton("setup_avatar.act.crop","txt.common.done"){crop=!crop}
                    }
                    KButton(if(avatar)"setup_avatar.act.next" else "setup_icon.act.next","txt.common.next",preview!=null && !app.busy){
                        scope.launch { app.uploadPhoto(uri,avatar) }
                    }
                }
                if(app.busy) CircularProgressIndicator(Modifier.testTag(if(avatar)"setup_avatar.st.uploading" else "setup_icon.st.uploading"))
                if(app.error!=null) KText(if(avatar)"setup_avatar.st.failed" else "setup_icon.st.failed","txt.profile.upload_failed")
                KButton(if(avatar)"setup_avatar.act.logout" else "setup_icon.act.logout","txt.common.logout"){dialog="logout"}
                KButton(if(avatar)"setup_avatar.act.withdraw" else "setup_icon.act.withdraw","txt.account.delete"){app.screen="withdraw"}
            }
            "invite_scan" -> {
                KText("invite_scan.title", "txt.invite.scan_title")
                KText("invite_scan.guide", "txt.invite.scan_guide")
                KButton("invite_scan.act.open_camera", "txt.invite.scan_button") {
                    if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) cameraOpen = true
                    else cameraPermission.launch(Manifest.permission.CAMERA)
                }
                if(app.error=="txt.invite.camera_denied") KText("invite_scan.st.camera_denied","txt.invite.camera_denied")
                if(app.error=="txt.invite.not_invite") KText("invite_scan.st.not_invite","txt.invite.not_invite")
                KButton("invite_scan.act.logout","txt.common.logout"){dialog="logout"}
                if (cameraOpen) InviteCamera { code -> cameraOpen = false; scope.launch { app.scan(code) } }
            }
            "invite_checking" -> when {
                app.error!=null -> {
                    KText("invite_checking.st.failed","txt.invite.failed")
                    KButton("invite_checking.act.rescan","txt.invite.rescan"){app.error=null;app.screen="invite_scan"}
                }
                app.inviteAccepted -> KText("invite_checking.st.accepted","txt.invite.accepted")
                else -> KText("invite_checking.message","txt.invite.checking")
            }
            "blocked_access" -> {
                KText(if(app.blocked=="suspended") "blocked_access.st.suspended" else "blocked_access.st.withdrawn", if (app.blocked == "suspended") "txt.access.suspended" else "txt.access.withdrawn")
                KButton("blocked_access.act.logout", "txt.common.logout") { dialog = "logout" }
                if (app.blocked == "suspended") KButton("blocked_access.act.withdraw", "txt.account.delete") { app.screen = "withdraw" }
            }
            "withdraw" -> {
                if(app.busy) CircularProgressIndicator(Modifier.testTag("withdraw.st.working"))
                KText("withdraw.title", "txt.withdraw.title")
                KText("withdraw.detail", "txt.withdraw.detail")
                KButton("withdraw.act.confirm", "txt.withdraw.confirm") { dialog = "withdraw" }
                KButton("withdraw.act.cancel", "txt.common.cancel") { scope.launch { app.refresh() } }
            }
            "welcome_done" -> {
                var seconds by remember { mutableIntStateOf(3) }
                LaunchedEffect(Unit) {
                    app.refreshProfile()
                    while(seconds>0){kotlinx.coroutines.delay(1000);seconds--}
                    app.screen="home"
                }
                Text(TextCatalog.get("txt.setup.done_name",mapOf("名前" to (app.profile?.optString("name") ?: app.name))),Modifier.testTag("welcome_done.name"))
                KText("welcome_done.message","txt.setup.done_message")
                Text(TextCatalog.get("txt.setup.done_countdown",mapOf("秒" to seconds.toString())),Modifier.testTag("welcome_done.countdown"))
                KButton("welcome_done.act.go_home","txt.setup.go_home"){app.screen="home"}
            }
            "home" -> {
                ModePicker(app, "home.ghost_toggle")
                KButton("home.act.create_pin","txt.pin.create_title") {
                    scope.launch { app.refreshMap(); editing = JSONObject() }
                }
                KButton("home.act.refresh","txt.common.retry") { scope.launch { app.refreshHome() } }
                Text(TextCatalog.get("txt.tab.home"),Modifier.testTag("home.logo"))
                app.inviteRemaining?.let {
                    Column(Modifier.testTag("home.invite_banner")) {
                        Text(TextCatalog.get("txt.home.invite_remaining",mapOf("数" to it.toString())),Modifier.testTag("home.invite_banner.remaining"))
                        KButton("home.invite_banner.act.open","txt.home.invite_banner"){app.screen="invite"}
                    }
                }
                if(app.homePins?.people("pins")?.isEmpty()==true) KText("home.st.empty","txt.home.empty")
                val pins = app.homePins
                if (pins != null) for ((section, key) in listOf(
                    HomeSection.MINE to "txt.home.section_mine",
                    HomeSection.RECRUITING to "txt.home.section_recruiting",
                    HomeSection.PLAIN to "txt.home.section_plain",
                    HomeSection.JOINED to "txt.home.section_joined")) {
                    KText(when(section) {
                        HomeSection.MINE->"home.section.mine"
                        HomeSection.JOINED->"home.section.joined"
                        HomeSection.PLAIN->"home.section.plain"
                        HomeSection.RECRUITING->"home.section.recruiting"
                    },key)
                    val rows=HomePins.rows(pins,section,Instant.now())
                    if(rows.isEmpty()) KText(when(section) {
                        HomeSection.MINE->"home.section.mine.st.empty"
                        HomeSection.JOINED->"home.section.joined.st.empty"
                        HomeSection.PLAIN->"home.section.plain.st.empty"
                        HomeSection.RECRUITING->"home.section.recruiting.st.empty"
                    },"txt.home.empty")
                    for(pin in rows) HomeRow(app,pin,{ feedback(view,Feedback.PIN);selectedPin=pin },{
                        val place=pin.getJSONObject("place")
                        focus=Location("pin").apply { latitude=place.getDouble("lat");longitude=place.getDouble("lon") }
                        app.screen="map"
                    },{person=it})
                }
            }
            "inbox" -> {
                Inbox(app){selectedPin=it}
            }
            "settings" -> {
                Text(app.profile?.optString("name").orEmpty(), Modifier.testTag("settings.me"))
                Text(TextCatalog.get("txt.tab.settings"),Modifier.testTag("settings.brand"))
                Links(app,true)
                KButton("settings.act.logout","txt.common.logout"){dialog="logout"}
                KButton("settings.act.profile", "txt.settings.profile") { app.screen = "profile" }
                KButton("settings.act.invite", "txt.settings.invite") { app.screen = "invite" }
                KButton("settings.act.street_icon", "txt.settings.street_icon") { app.screen = "street_icon" }
                KButton("settings.act.blocks", "txt.settings.blocks") { app.screen = "blocks" }
                KButton("settings.act.account", "txt.settings.account") { app.screen = "account" }
                if (app.operator) KButton("settings.act.operator", "txt.settings.operator") { app.screen = "op_home" }
            }
            "op_home","op_members","op_reports","op_invites","op_stickers","op_policy","op_filter" -> Operator(app)
            "profile" -> ProfilePanel(app) {picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))}
            "invite" -> Invitation(app)
            "blocks" -> Blocks(app)
            "street_icon" -> StreetIcon(app) {picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))}
            "account" -> {
                if (app.screen == "account") {
                    app.emailChange?.let { form ->
                        var input by remember(form.step) { mutableStateOf("") }
                        Text(form.current,Modifier.testTag("account.email"))
                        when (form.step) {
                            "pending" -> KText("account.change.st.pending","txt.account.change_pending")
                            "code_current" -> KText("account.change.st.sent","txt.account.codes_sent")
                            "code_new" -> KText("account.change.st.one_left","txt.account.one_left")
                            "done" -> KText("account.change.st.done","txt.account.changed")
                        }
                        val address = form.step == "new_email"
                        if (address || form.step.startsWith("code_")) {
                            OutlinedTextField(if (address) form.target else input, {
                                if (address) form.target = it else input = it.filter(Char::isDigit).take(6)
                            }, label = { Text(TextCatalog.get("txt.account.${form.step}_label")) },
                                modifier = Modifier.testTag(when(form.step) { "new_email"->"account.change.act.new_email"; "code_current"->"account.change.act.code_current"; else->"account.change.act.code_new" }))
                            KButton("account.change.act.submit","txt.common.next",!app.busy && if (address)
                                android.util.Patterns.EMAIL_ADDRESS.matcher(form.target.trim()).matches() else input.length == 6) {
                                scope.launch { app.confirmEmail(input) }
                            }
                            app.error?.let { KText("account.change.st.failed",it) }
                        } else KButton("account.act.change_email","txt.account.change_email",!app.busy) { form.begin() }
                        if (form.step !in setOf("","done")) KButton("account.change.act.cancel","txt.common.cancel",!app.busy) { form.cancel() }
                    }
                    KButton("account.act.logout","txt.common.logout") { dialog = "logout" }
                    KButton("account.act.delete","txt.account.delete") { app.screen = "withdraw" }
                }
                KButton("account.act.back","txt.common.back"){app.screen="settings"}
            }
        }
        if (app.registeredNotice) KText("auth_code.st.registered_notice", "txt.auth.already_registered")
        if(app.screen !in setOf("auth_email","auth_code")) app.error?.let { KText("cmp.toast",it) }
        if (app.busy || app.reading) CircularProgressIndicator()
        app.readState?.let { state ->
            KButton("cmp.toast.act.retry","txt.common.retry") {
                scope.launch { when(app.screen) {
                    "home"->app.refreshHome()
                    "inbox"->app.refreshNotifications()
                    "profile","settings"->app.refreshProfile()
                    else->app.refresh()
                } }
            }
            KText(if(app.screen=="home") "home.st.error" else "cmp.toast",if(state=="st.offline") "txt.common.offline_read" else "txt.common.failed")
        }
    }
    if(app.screen in setOf("home","inbox","settings")) Tabs(app)
    }
    LaunchedEffect(app.screen) {
        when (app.screen) {
            "home" -> { app.refreshHome(); if(app.readState==null) app.refreshNotifications() }
            "inbox" -> app.refreshNotifications()
            "profile","settings" -> app.refreshProfile()
            "account" -> app.loadEmail()

        }
    }
    if (dialog.isNotEmpty()) AlertDialog(onDismissRequest = { dialog = "" },
        title = { Text(TextCatalog.get(if (dialog == "logout") "txt.common.logout" else "txt.withdraw.title")) },
        confirmButton = { TextButton(onClick = { val action = dialog; dialog = ""; scope.launch { if (action == "logout") app.logout() else app.withdraw() } }) { Text(TextCatalog.get(if (dialog == "logout") "txt.common.logout" else "txt.withdraw.confirm")) } },
        dismissButton = { TextButton(onClick = { dialog = "" }) { Text(TextCatalog.get("txt.common.cancel")) } })
}

@Composable internal fun KText(tag: String, key: String) { Text(TextCatalog.get(key), Modifier.testTag(tag)) }
@Composable internal fun KButton(tag: String, key: String, enabled: Boolean = true, action: () -> Unit) {
    Button(onClick = action, enabled = enabled, modifier = Modifier.testTag(tag)) { Text(TextCatalog.get(key)) }
}

@Composable private fun ModePicker(app: AccountApp, tag: String) {
    val scope = rememberCoroutineScope()
    var open by remember { mutableStateOf(false) }
    Box(Modifier.testTag(tag)) {
        Box(Modifier.testTag(when {
            app.visitState.startsWith("switching") -> "cmp.ghost_toggle.st.switching"
            app.hidden -> "cmp.ghost_toggle.st.ghost"
            else -> "cmp.ghost_toggle.st.public"
        })) {
        KButton("cmp.ghost_toggle", if (app.hidden) "txt.map.mode_ghost" else "txt.map.mode_public") { open = true }
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            Text(TextCatalog.get("txt.map.ghost_note"),Modifier.padding(12.dp))
            for (value in listOf(false,true)) DropdownMenuItem(
                text = { Text(TextCatalog.get(if (value) "txt.map.mode_ghost" else "txt.map.mode_public")) },
                enabled = value != app.hidden,
                onClick = { open = false; scope.launch { app.changeMode(value) } })
        }
    }
}

internal fun photoBytes(context: android.content.Context, uri: Uri): ByteArray {
            val bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.contentResolver, uri)) { decoder,_,_ -> decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE }
            val side = minOf(bitmap.width, bitmap.height)
            val square = Bitmap.createBitmap(bitmap, (bitmap.width - side) / 2, (bitmap.height - side) / 2, side, side)
            val scaled = Bitmap.createScaledBitmap(square, minOf(side, 512), minOf(side, 512), true)
            var bytes = byteArrayOf()
            for (quality in 90 downTo 30 step 10) {
                val stream = ByteArrayOutputStream()
                scaled.compress(Bitmap.CompressFormat.JPEG, quality, stream)
                bytes = stream.toByteArray()
                if (bytes.size <= 2097152) break
            }
            if (bytes.isEmpty() || bytes.size > 2097152) throw ClientFailure("invalid_input")
    return bytes
}

internal fun completeLogout(api:StreetCalling,visit:VisitCoordinator?,record:IntentStore?,serverLogout:()->Unit,clear:()->Unit) {
    api.call("push_registration",JSONObject().put("action","remove"))
    visit?.exit("logout")
    serverLogout()
    clear()
    record?.erase()
}
