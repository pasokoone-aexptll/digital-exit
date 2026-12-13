package sh.dreamcloud.exit

import android.os.Bundle
import android.content.Intent
import android.app.Activity
import android.os.SystemClock
import android.net.Uri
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
                if (requestedScreen == "inbox" && app.screen in setOf("home", "map", "settings", "inbox")) { app.screen = "inbox"; requestedScreen = null }
            }
            MaterialTheme { Surface { AccountScreen(app) } }
        }
    }
    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); requestedScreen = intent.getStringExtra("destination") }
}

private class AccountApp(private val context: android.content.Context) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val transport = if (BuildConfig.SUPABASE_URL.isNotBlank() && BuildConfig.SUPABASE_PUBLIC_KEY.isNotBlank())
        Transport(BuildConfig.SUPABASE_URL, BuildConfig.SUPABASE_PUBLIC_KEY) else null
    private val auth = transport?.let { AuthSession(it, KeystoreCredentials(context)) }
    private val api = if (transport != null && auth != null) StreetClient(transport, auth) else null
    private val router = if (auth != null && api != null) AccountRouter(auth) { api } else null
    private val mapRepository = api?.let(::MapRepository)
    var screen by mutableStateOf("launch")
    var error by mutableStateOf<String?>(null)
    var busy by mutableStateOf(false)
    var creating by mutableStateOf(false)
    var email by mutableStateOf("")
    var code by mutableStateOf("")
    var password by mutableStateOf("")
    var sentAt by mutableLongStateOf(0L)
    var sentEmail by mutableStateOf("")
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
    var mapMessages by mutableStateOf<List<JSONObject>>(emptyList())
    var mapStateKey by mutableStateOf<String?>(null)
    var homePins by mutableStateOf<JSONObject?>(null)
    var inviteRemaining by mutableStateOf<Int?>(null)
    var notifications by mutableStateOf<List<JSONObject>>(emptyList())
    var profile by mutableStateOf<JSONObject?>(null)
    var operator by mutableStateOf(false)
    var operatorRows by mutableStateOf<List<JSONObject>>(emptyList())
    private var foreground = true
    private var signals: RealtimeSignals? = null
    private var signalSession: java.util.UUID? = null
    private var visitCoordinator: VisitCoordinator? = null
    private var visitSession: java.util.UUID? = null
    private var visitIntent: IntentStore? = null
    private var locationStarted = false
    var visitState by mutableStateOf("not_joined")
    val reviewAccount get() = router?.account?.review == true
    private fun ensureVisit(): VisitCoordinator? {
        val credentials = auth?.current() ?: return null
        if (visitCoordinator == null || visitSession != credentials.sessionId) {
            VisitLocationEvents.listener = null
            val intent = IntentStore(context, BuildConfig.SUPABASE_URL, credentials.sessionId)
            visitIntent = intent; visitSession = credentials.sessionId
            visitCoordinator = VisitCoordinator(api ?: return null, intent, ServerClock())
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
            if (visitState !in setOf("observing", "ghost", "no_location")) stopLocation()
        }
    }
    private fun startLocation() {
        if (locationStarted || reviewAccount || visitState !in setOf("observing", "ghost", "no_location")) return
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
        try { withContext(Dispatchers.IO) { coordinator.resume() }; visitState = coordinator.state; startLocation() }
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
            error = if (failure is ClientFailure && failure.reason == "offline") "txt.entry.network_failed" else "txt.entry.nfc_failed"
        }
    }
    suspend fun exitVisit(reason: String = "manual") {
        val coordinator = ensureVisit() ?: return
        stopLocation()
        try { withContext(Dispatchers.IO) { coordinator.exit(reason) }; visitState = coordinator.state }
        catch (_: Exception) { visitState = "exit_pending"; error = "txt.common.offline_write" }
    }
    fun foreground(active: Boolean) {
        foreground = active
        if (active) scope.launch { startSignals() } else signals?.stop()
    }
    fun close() { stopLocation(); signals?.close(); signals = null; scope.cancel() }
    private suspend fun startSignals() {
        if (!foreground || router?.account?.status != "active") return
        val credentials = auth?.current() ?: return
        if (signals == null || signalSession != credentials.sessionId) {
            signals?.close(); signals = null; signalSession = credentials.sessionId
            val streetId = runCatching { withContext(Dispatchers.IO) { api!!.call("street_get").getString("id") } }.getOrNull() ?: return
            signals = RealtimeSignals(BuildConfig.SUPABASE_URL, BuildConfig.SUPABASE_PUBLIC_KEY,
                streetId, credentials.userId.toString(), { auth!!.authorize() }) { event ->
                scope.launch {
                    when (event) {
                        SignalEvent.Connected -> {
                            if (screen == "map") refreshMap()
                            if (screen == "inbox") refreshNotifications()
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
        signals?.start()
    }
    suspend fun refreshOperator(kind: String) {
        if (!operator || kind !in setOf("op_members", "op_reports", "op_invites", "op_stickers")) return
        run {
            val response = api!!.call(kind)
            val rows = response.optJSONArray(kind.removePrefix("op_") )
            operatorRows = if (rows == null) emptyList() else (0 until rows.length()).map(rows::getJSONObject)
        }
    }
    suspend fun refreshHome() {
        run {
            homePins = api!!.call("pin_list")
            inviteRemaining = api.call("invite_list").optInt("remaining")
        }
    }
    suspend fun refreshNotifications() {
        run {
            val result = api!!.call("notification_list").optJSONArray("items")
            notifications = if (result == null) emptyList() else (0 until result.length()).map(result::getJSONObject)
        }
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
    suspend fun attend(id: String, action: String) = run {
        submit("pin_attend",JSONObject().put("id",id).put("action",action))
    }
    suspend fun acknowledge(id: String) {
        if (run { api!!.call("notification_ack",JSONObject().put("id",id)) }) refreshNotifications()
    }
    suspend fun reportPin(id: String, reason: String) = run {
        api!!.call("report_create",JSONObject().put("target_kind","pin").put("target_id",id)
            .put("reason",reason).put("description",""))
    }
    suspend fun refreshProfile() { run { profile = api!!.call("profile_get") } }
    suspend fun registerPush(token: String) {
        run { api!!.call("push_registration", JSONObject().put("action", "register").put("environment", "fcm").put("token", token)) }
    }
    suspend fun refreshMap(signal: String? = null) {
        val repository = mapRepository ?: return
        withContext(Dispatchers.IO) { repository.refresh(true, SystemClock.elapsedRealtime(), signal) }
        mapStreet = repository.street
        mapPresence = repository.presence
        mapPins = repository.pins
        mapCount = repository.presence?.optInt("count")?.toString()
        mapMessages = repository.messagesOldestFirst()
        mapStateKey = repository.stateKey
    }
    private suspend fun run(block: () -> Unit): Boolean {
        if (busy) return false
        busy = true; error = null
        return try { withContext(Dispatchers.IO) { block() }; true }
        catch (failure: Exception) {
            error = when {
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
        else { startSignals(); resumeVisit() }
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
            email = ""; code = ""; refresh()
            registeredNotice = creating && router?.account?.member == true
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
        screen = "invite_checking"
        if (run { api!!.call("invite_accept", JSONObject().put("code", code)) }) refresh()
        else { error = "txt.invite.failed"; screen = "invite_scan" }
    }
    suspend fun uploadPhoto(uri: Uri, avatar: Boolean) {
        if (run {
            val bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.contentResolver, uri))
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
            val prepared = api!!.call(if (avatar) "profile_get" else "street_icon_prepare")
            val path = prepared.getString(if (avatar) "avatar_upload_path" else "upload_path")
            transport!!.uploadJpeg(if (avatar) "avatars" else "street-icons", path, bytes, auth!!.authorize())
            api.call(if (avatar) "profile_avatar_set" else "street_icon_publish",
                if (avatar) JSONObject().put("path", path) else JSONObject().put("id", prepared.getString("id")))
        }) refresh()
    }
    suspend fun logout() {
        if (run {
            api!!.call("push_registration", JSONObject().put("action", "remove"))
            ensureVisit()?.exit("logout")
            auth!!.serverLogout(); auth.clear(); visitIntent?.erase()
        }) { stopLocation(); visitCoordinator = null; visitSession = null; refresh() }
    }
    suspend fun withdraw() {
        if (run { val ticket = api!!.call("withdraw_prepare").getString("ticket")
            api.call("withdraw_confirm", JSONObject().put("ticket", ticket)); auth!!.clear() }) refresh()
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable private fun AccountScreen(app: AccountApp) {
    val scope = rememberCoroutineScope()
    val contextForPush = LocalContext.current
    var pushAsked by remember { mutableStateOf(false) }
    val pushPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted && FirebaseApp.getApps(contextForPush).isNotEmpty()) {
            FirebaseMessaging.getInstance().token.addOnSuccessListener { token -> scope.launch { app.registerPush(token) } }
        }
    }
    LaunchedEffect(app.screen) {
        if (app.screen == "home" && !pushAsked && FirebaseApp.getApps(contextForPush).isNotEmpty()) {
            pushAsked = true
            if (ContextCompat.checkSelfPermission(contextForPush, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED)
                FirebaseMessaging.getInstance().token.addOnSuccessListener { token -> scope.launch { app.registerPush(token) } }
            else pushPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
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
        Column(Modifier.fillMaxSize()) {
            Box(Modifier.weight(1f).fillMaxWidth()) { MapSurface(app.mapStreet, app.mapPresence, app.mapPins) }
            Text(app.mapCount ?: "—", Modifier.testTag("map.street_count"))
            Box(Modifier.testTag("map.act.entry_switch.st.${if (app.visitState in setOf("observing", "ghost")) "on" else "off"}")) {
            KButton("map.act.entry_switch", if (app.visitState in setOf("observing", "ghost")) "txt.exit.confirm" else "txt.entry.review_enter") {
                if (app.visitState in setOf("observing", "ghost")) exitOpen = true
                else if (ContextCompat.checkSelfPermission(contextForPush, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
                    ContextCompat.checkSelfPermission(contextForPush, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED) permissionGranted()
                else locationPermission.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION))
            }
            }
            KText("map.visit_state", if (app.visitState == "location_permission_lost") "txt.state.location_lost" else "txt.state.${app.visitState}")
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
            androidx.compose.foundation.lazy.LazyColumn(Modifier.weight(0.6f).fillMaxWidth(), reverseLayout = true) {
                items(app.mapMessages.size) { index ->
                    val message = app.mapMessages[app.mapMessages.lastIndex-index]
                    if (!message.isNull("body")) Text(message.getString("body"), Modifier.testTag("map.chat.messages.row.body"))
                }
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
            if (app.mapStateKey == "st.offline") KText("map.toast", "txt.common.offline_read")
            app.error?.let { KText("map.error", it) }
            KButton("tab.home", "txt.tab.home") { app.screen = "home" }
        }
        if (nfcOpen) {
            DisposableEffect(nfcOpen) {
                val started = SystemClock.elapsedRealtime()
                val reader = StickerReader(contextForPush as Activity) { identifier ->
                    if (identifier == null) { app.error = "txt.entry.nfc_failed"; nfcOpen = false }
                    else scope.launch {
                        app.enterVisit(identifier)
                        val wait = 3000L - (SystemClock.elapsedRealtime() - started)
                        if (wait > 0) kotlinx.coroutines.delay(wait)
                        nfcOpen = false
                    }
                }
                if (!reader.start()) { app.error = "txt.entry.nfc_failed"; nfcOpen = false }
                onDispose { reader.stop() }
            }
            ModalBottomSheet(onDismissRequest = { nfcOpen = false }) { KText("entry.st.reading", "txt.entry.nfc_prompt") }
        }
        if (reviewOpen) AlertDialog(onDismissRequest = { reviewOpen = false },
            title = { Text(TextCatalog.get("txt.entry.review_note")) },
            confirmButton = { TextButton(onClick = { reviewOpen = false; scope.launch { app.enterVisit() } }, Modifier.testTag("entry.act.review_enter")) { Text(TextCatalog.get("txt.entry.review_enter")) } },
            dismissButton = { TextButton(onClick = { reviewOpen = false }, Modifier.testTag("entry.act.close")) { Text(TextCatalog.get("txt.common.cancel")) } })
        if (exitOpen) AlertDialog(onDismissRequest = { exitOpen = false },
            title = { Text(TextCatalog.get("txt.exit.title")) },
            text = { Text(TextCatalog.get("txt.exit.detail")) },
            confirmButton = { TextButton(onClick = { exitOpen = false; scope.launch { app.exitVisit() } }, Modifier.testTag("exit_dialog.act.confirm")) { Text(TextCatalog.get("txt.exit.confirm")) } },
            dismissButton = { TextButton(onClick = { exitOpen = false }, Modifier.testTag("exit_dialog.act.cancel")) { Text(TextCatalog.get("txt.common.cancel")) } })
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
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) scope.launch { app.uploadPhoto(uri, app.screen == "setup_avatar") }
    }
    var selectedPin by remember { mutableStateOf<JSONObject?>(null) }
    var joined by remember { mutableStateOf(false) }
    var reporting by remember { mutableStateOf(false) }
    selectedPin?.let { pin ->
        fun dismiss() { if (joined || reporting) { joined = false; reporting = false } else selectedPin = null }
        ModalBottomSheet(onDismissRequest = { dismiss() }) {
            Column(Modifier.padding(20.dp)) {
                if (joined) {
                    KText("pin_joined.title","txt.pin.joined_title")
                    KText("pin_joined.message","txt.pin.joined_message")
                    KButton("pin_joined.act.close","txt.common.close") { dismiss() }
                } else if (reporting) {
                    KText("report.title","txt.report.title")
                    var reason by remember { mutableStateOf("") }
                    for (option in listOf("spam","harassment","other"))
                        KButton("report.act.$option","txt.report.reason_$option",option != reason) { reason = option }
                    KButton("report.act.send","txt.report.send",reason.isNotEmpty() && !app.busy) {
                        scope.launch { if (app.reportPin(pin.getString("id"),reason)) { reporting = false; app.error = "txt.report.sent" } }
                    }
                } else {
                    Text(pin.optString("body"), Modifier.testTag("pin.body"))
                    val state = pin.optString("my_state")
                    if (state != "host") {
                        if (pin.optBoolean("recruiting")) {
                            val actions = when (state) {
                                "planned" -> listOf("arrive","cancel")
                                "arrived" -> listOf("leave")
                                else -> listOf("join")
                            }
                            for (action in actions) KButton("pin.act.main.st.$action","txt.pin.$action",!app.busy) {
                                scope.launch {
                                    if (app.attend(pin.getString("id"),action)) {
                                        joined = action == "join"
                                        selectedPin = if (joined) JSONObject(pin.toString()).put("my_state","planned") else null
                                        app.refreshHome()
                                    }
                                }
                            }
                        }
                        KButton("pin.act.report","txt.report.report") { reporting = true }
                    }
                    KButton("pin.act.close","txt.common.close") { dismiss() }
                }
                app.error?.let { KText("pin.error",it) }
            }
        }
    }
    var dialog by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        when (app.screen) {
            "launch" -> {
                CircularProgressIndicator(Modifier.testTag("launch.st.playing"))
                if (app.error == "txt.common.offline_read") KButton("launch.act.retry", "txt.common.retry") { scope.launch { app.refresh() } }
            }
            "welcome" -> {
                KText("welcome.title", "txt.auth.welcome_title")
                KButton("welcome.act.create", "txt.auth.create_account") { app.choose(true) }
                KButton("welcome.act.login", "txt.auth.have_account") { app.choose(false) }
                KText("welcome.note", "txt.auth.invite_required")
                KButton("welcome.act.review_entry", "txt.auth.review_entry") { app.screen = "review_login" }
            }
            "auth_email" -> {
                KText("auth_email.title", if (app.creating) "txt.auth.email_title_create" else "txt.auth.email_title_login")
                OutlinedTextField(app.email, { app.email = it }, label = { Text(TextCatalog.get("txt.auth.email_placeholder")) }, modifier = Modifier.testTag("auth_email.act.email"))
                KButton("auth_email.act.send", "txt.auth.touch_to_send") { scope.launch { app.sendCode() } }
                KButton("auth_email.act.back", "txt.common.back") { app.screen = "welcome" }
            }
            "auth_code" -> {
                var tick by remember(app.sentAt) { mutableLongStateOf(SystemClock.elapsedRealtime()) }
                LaunchedEffect(app.sentAt) {
                    while (app.screen == "auth_code") { tick = SystemClock.elapsedRealtime(); kotlinx.coroutines.delay(1000) }
                }
                KText("auth_code.sent", "txt.auth.code_sent")
                OutlinedTextField(app.code, { app.code = it.filter { char -> char in '0'..'9' }.take(6); if (app.code.length == 6) scope.launch { app.verify() } }, modifier = Modifier.testTag("auth_code.act.code"))
                val remaining = AuthCodeTimer.remainingSeconds(app.sentAt, tick)
                if (remaining > 0) KText("auth_code.resend_wait", "txt.auth.resend_wait")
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
                KText("consent.age_private", "txt.consent.age_private")
                KText("consent.meetup_notice", "txt.consent.meetup_notice")
                Row(Modifier.testTag("consent.act.agree_switch")) { Checkbox(app.agreed, { app.agreed = it }); Text(TextCatalog.get("txt.consent.agree_label")) }
                KButton("consent.act.next", "txt.consent.next", app.agreed && (app.age == "18_plus" || (app.age == "13_17" && app.guardian))) { scope.launch { app.consent() } }
                KButton("consent.act.decline", "txt.consent.decline_unregistered") { scope.launch { app.decline() } }
            }
            "setup_name" -> {
                KText("setup_name.title", "txt.setup.name_title")
                OutlinedTextField(app.name, { app.name = it }, modifier = Modifier.testTag("setup_name.act.name"))
                KButton("setup_name.act.next", "txt.common.next") { scope.launch { app.saveName() } }
            }
            "setup_avatar", "setup_icon" -> {
                KText("${app.screen}.title", if (app.screen == "setup_avatar") "txt.setup.avatar_title" else "txt.setup.icon_title")
                KText("${app.screen}.note", if (app.screen == "setup_avatar") "txt.profile.avatar_note" else "txt.icon.pool_note")
                KButton("${app.screen}.act.pick", "txt.profile.pick_photo") {
                    picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                }
            }
            "invite_scan" -> {
                KText("invite_scan.title", "txt.invite.scan_title")
                KText("invite_scan.guide", "txt.invite.scan_guide")
                KButton("invite_scan.act.open_camera", "txt.invite.scan_button") {
                    if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) cameraOpen = true
                    else cameraPermission.launch(Manifest.permission.CAMERA)
                }
                if (cameraOpen) InviteCamera { code -> cameraOpen = false; scope.launch { app.scan(code) } }
            }
            "invite_checking" -> KText("invite_checking.message", "txt.invite.checking")
            "blocked_access" -> {
                KText("blocked_access.st.${app.blocked}", if (app.blocked == "suspended") "txt.access.suspended" else "txt.access.withdrawn")
                KButton("blocked_access.act.logout", "txt.common.logout") { dialog = "logout" }
                if (app.blocked == "suspended") KButton("blocked_access.act.withdraw", "txt.account.delete") { app.screen = "withdraw" }
            }
            "withdraw" -> {
                KText("withdraw.title", "txt.withdraw.title")
                KText("withdraw.detail", "txt.withdraw.detail")
                KButton("withdraw.act.confirm", "txt.withdraw.confirm") { dialog = "withdraw" }
                KButton("withdraw.act.cancel", "txt.common.cancel") { scope.launch { app.refresh() } }
            }
            "welcome_done" -> KButton("welcome_done.act.go_home", "txt.setup.go_home") { app.screen = "home" }
            "home" -> {
                KText("home.title", "txt.tab.home")
                app.inviteRemaining?.let { Text(it.toString(), Modifier.testTag("home.invite_remaining")) }
                val pins = app.homePins
                if (pins != null) for ((section, key) in listOf(
                    HomeSection.MINE to "txt.home.section_mine",
                    HomeSection.RECRUITING to "txt.home.section_recruiting",
                    HomeSection.PLAIN to "txt.home.section_plain",
                    HomeSection.JOINED to "txt.home.section_joined")) {
                    KText("home.section.${section.name.lowercase()}", key)
                    for (pin in HomePins.rows(pins, section, Instant.now())) {
                        TextButton(onClick = { selectedPin = pin }) { Text(pin.optString("body"), Modifier.testTag("home.pins.row.body")) }
                    }
                }
                KButton("tab.map", "txt.tab.map") { app.screen = "map" }
                KButton("tab.inbox", "txt.tab.inbox") { app.screen = "inbox" }
                KButton("tab.settings", "txt.tab.settings") { app.screen = "settings" }
            }
            "inbox" -> {
                KText("inbox.title", "txt.tab.inbox")
                for (notice in app.notifications) {
                    val key = "txt.notice.${notice.optString("kind")}" 
                    KText("inbox.row", key)
                    KButton("inbox_detail.act.ack","txt.inbox.ack",!app.busy) { scope.launch { app.acknowledge(notice.getString("id")) } }
                }
                KButton("tab.home", "txt.tab.home") { app.screen = "home" }
            }
            "settings" -> {
                KText("settings.title", "txt.tab.settings")
                KButton("settings.act.profile", "txt.settings.profile") { app.screen = "profile" }
                KButton("settings.act.invite", "txt.settings.invite") { app.screen = "invite" }
                KButton("settings.act.street_icon", "txt.settings.street_icon") { app.screen = "street_icon" }
                KButton("settings.act.blocks", "txt.settings.blocks") { app.screen = "blocks" }
                KButton("settings.act.account", "txt.settings.account") { app.screen = "account" }
                if (app.operator) KButton("settings.act.operator", "txt.settings.operator") { app.screen = "op_home" }
                KButton("tab.home", "txt.tab.home") { app.screen = "home" }
            }
            "op_home" -> {
                KText("op_home.title", "txt.settings.operator")
                for ((screen, key) in listOf("op_members" to "txt.op.home_members", "op_reports" to "txt.op.home_reports",
                    "op_invites" to "txt.op.home_invites", "op_stickers" to "txt.op.home_stickers"))
                    KButton("op_home.act.${screen.removePrefix("op_")}", key) { app.screen = screen }
                KButton("op_home.act.back", "txt.common.back") { app.screen = "settings" }
            }
            "op_members", "op_reports", "op_invites", "op_stickers" -> {
                KText("${app.screen}.title", "txt.op.home_${app.screen.removePrefix("op_")}")
                for (row in app.operatorRows) Text(row.optString("name", row.optString("id")), Modifier.testTag("${app.screen}.list.row"))
                KButton("${app.screen}.act.back", "txt.common.back") { app.screen = "op_home" }
            }
            "profile" -> {
                KText("profile.title", "txt.settings.profile")
                app.profile?.optString("name")?.let { Text(it, Modifier.testTag("profile.name")) }
                KButton("profile.act.back", "txt.common.back") { app.screen = "settings" }
            }
            "invite", "street_icon", "blocks", "account" -> {
                KText("${app.screen}.title", when (app.screen) {
                    "invite" -> "txt.settings.invite"
                    "street_icon" -> "txt.settings.street_icon"
                    "blocks" -> "txt.settings.blocks"
                    else -> "txt.settings.account"
                })
                if (app.screen == "account") {
                    KButton("account.act.logout","txt.common.logout") { dialog = "logout" }
                    KButton("account.act.delete","txt.account.delete") { app.screen = "withdraw" }
                }
                if (app.screen == "street_icon") KButton("street_icon.act.pick","txt.profile.pick_photo") {
                    picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                }
                KButton("${app.screen}.act.back", "txt.common.back") { app.screen = "settings" }
            }
        }
        if (app.registeredNotice) KText("auth_code.st.registered_notice", "txt.auth.already_registered")
        app.error?.let { KText("${app.screen}.error", it) }
        if (app.busy) CircularProgressIndicator()
    }
    LaunchedEffect(app.screen) {
        when (app.screen) {
            "home" -> app.refreshHome()
            "inbox" -> app.refreshNotifications()
            "profile" -> app.refreshProfile()
            "op_members", "op_reports", "op_invites", "op_stickers" -> app.refreshOperator(app.screen)
        }
    }
    if (dialog.isNotEmpty()) AlertDialog(onDismissRequest = { dialog = "" },
        title = { Text(TextCatalog.get(if (dialog == "logout") "txt.common.logout" else "txt.withdraw.title")) },
        confirmButton = { TextButton(onClick = { val action = dialog; dialog = ""; scope.launch { if (action == "logout") app.logout() else app.withdraw() } }) { Text(TextCatalog.get(if (dialog == "logout") "txt.common.logout" else "txt.withdraw.confirm")) } },
        dismissButton = { TextButton(onClick = { dialog = "" }) { Text(TextCatalog.get("txt.common.cancel")) } })
}

@Composable private fun KText(tag: String, key: String) { Text(TextCatalog.get(key), Modifier.testTag(tag)) }
@Composable private fun KButton(tag: String, key: String, enabled: Boolean = true, action: () -> Unit) {
    Button(onClick = action, enabled = enabled, modifier = Modifier.testTag(tag)) { Text(TextCatalog.get(key)) }
}
