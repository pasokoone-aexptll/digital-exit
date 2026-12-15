package sh.dreamcloud.exit

import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import kotlinx.coroutines.*
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId

internal fun inviteBitmap(code:String):Bitmap {
    require(code.matches(Regex("[A-Z0-9]{16}")))
    val bits=QRCodeWriter().encode(code,BarcodeFormat.QR_CODE,384,384)
    return Bitmap.createBitmap(IntArray(384*384){ if(bits[it%384,it/384]) android.graphics.Color.BLACK else android.graphics.Color.WHITE },
        384,384,Bitmap.Config.ARGB_8888)
}

@Composable internal fun Invitation(app:AccountApp) {
    var data by remember { mutableStateOf<JSONObject?>(null) }
    var revoke by remember { mutableStateOf<String?>(null) }
    val scope=rememberCoroutineScope()
    suspend fun load() { app.readData("invite_list")?.let { data=it } }
    LaunchedEffect(Unit){load()}
    KButton("invite.act.back","txt.common.back"){app.screen="settings"}
    val info=data ?: return
    val current=info.optJSONObject("current")
    val count=info.optInt("remaining")
    Text(TextCatalog.get("txt.invite.remaining_format",mapOf("数" to count.toString())),Modifier.testTag("invite.remaining"))
    if(info.optBoolean("paused")) { KText("invite.st.paused","txt.invite.paused"); return }
    if(current!=null) {
        val code=current.getString("code")
        Image(remember(code){inviteBitmap(code).asImageBitmap()},TextCatalog.get("txt.settings.invite"),Modifier.size(236.dp).testTag("invite.qr"))
        val date=Instant.parse(current.getString("expires_at")).atZone(ZoneId.systemDefault()).toLocalDate()
        Text(TextCatalog.get("txt.invite.expires_format",mapOf("年-月-日" to date.toString())),Modifier.testTag("invite.expires"))
        KButton("invite.act.reissue","txt.invite.reissue",!app.busy){
            scope.launch { if(app.perform("invite_create",JSONObject().put("id",current.getString("id")))) load() }
        }
        TextButton(onClick={revoke=current.getString("id")}){ Text(TextCatalog.get("txt.invite.revoke")) }
    } else KText("invite.st.no_current","txt.invite.history_empty")
    if(count>0) KButton("invite.act.issue","txt.invite.issue",!app.busy){
        scope.launch { if(app.perform("invite_create",JSONObject())) load() }
    } else KText("invite.st.limit","txt.invite.limit")
    revoke?.let { id -> ConfirmAction("txt.invite.revoke_confirm",{revoke=null}){
        revoke=null
        scope.launch { if(app.perform("invite_revoke",JSONObject().put("id",id))) load() }
    } }
}

@Composable internal fun Blocks(app:AccountApp) {
    val scope=rememberCoroutineScope()
    var query by remember { mutableStateOf("") }
    var results by remember { mutableStateOf<List<JSONObject>?>(null) }
    var blocked by remember { mutableStateOf<List<JSONObject>?>(null) }
    var pending by remember { mutableStateOf<Pair<String,Boolean>?>(null) }
    suspend fun load(){
        app.readData("block_list")?.getJSONArray("people")?.let { rows -> blocked=(0 until rows.length()).map(rows::getJSONObject) }
    }
    LaunchedEffect(Unit){load()}
    LaunchedEffect(query) {
        results=null
        if(query.isNotBlank()) {
            delay(250)
            val args=JSONObject().put("query",query.trim()).put("for","block")
            app.readData("member_search",args)?.getJSONArray("people")?.let { rows -> results=(0 until rows.length()).map(rows::getJSONObject) }
        }
    }
    KText("blocks.note","txt.block.note")
    KButton("blocks.act.back","txt.common.back"){app.screen="settings"}
    OutlinedTextField(query,{query=it.take(10)},Modifier.testTag("blocks.act.search"),label={Text(TextCatalog.get("txt.block.search_placeholder"))})
    if(results?.isEmpty()==true) KText("blocks.results.st.empty","txt.block.not_found")
    for(person in results.orEmpty()) {
        Text(person.optString("name"),Modifier.testTag("blocks.results.row"))
        KButton("blocks.results.row.act.block","txt.block.block",blocked?.none { it.getString("id")==person.getString("id") }==true) {
            pending=person.getString("id") to true
        }
    }
    if(blocked?.isEmpty()==true) KText("blocks.list.st.empty","txt.block.list_empty")
    for(person in blocked.orEmpty()) {
        Text(person.optString("name"),Modifier.testTag("blocks.list.row"))
        KButton("blocks.list.row.act.unblock","txt.block.unblock"){pending=person.getString("id") to false}
    }
    pending?.let { (id,value) -> ConfirmAction(if(value) "txt.block.confirm" else "txt.block.unblock_confirm",{pending=null}){
        pending=null
        scope.launch { if(app.perform("block_set",JSONObject().put("id",id).put("blocked",value))) {query="";load()} }
    } }
}

@Composable internal fun Photo(app:AccountApp,tag:String?,bucket:String,path:String?,version:String?=null) {
    val picture by produceState<Bitmap?>(null,path,version) {
        value=null
        if(!path.isNullOrBlank() && path!="null") value=app.photo(bucket,path)
    }
    Box(Modifier.size(80.dp).then(if(tag==null) Modifier else Modifier.testTag(tag))) {
        picture?.let { Image(it.asImageBitmap(),TextCatalog.get(if(bucket=="avatars") "txt.settings.profile" else "txt.settings.street_icon"),Modifier.fillMaxSize()) }
    }
}

@Composable internal fun ProfilePanel(app:AccountApp,pick:()->Unit) {
    val scope=rememberCoroutineScope()
    var name by remember(app.profile){mutableStateOf(app.profile?.optString("name").orEmpty())}
    var saved by remember { mutableStateOf(false) }
    Photo(app,"profile_edit.avatar","avatars",app.profile?.optString("avatar_path"),app.profile?.optString("avatar_version"))
    KButton("profile_edit.act.pick","txt.profile.change_photo"){pick()}
    OutlinedTextField(name,{name=it; saved=false},Modifier.testTag("profile_edit.act.name"),label={Text(TextCatalog.get("txt.profile.name_placeholder"))})
    KButton("profile_edit.act.save","txt.common.save",!app.busy && name.isNotBlank()){
        scope.launch {
            saved=app.perform("profile_save",JSONObject().put("name",name))
            if(saved) app.refreshProfile()
        }
    }
    if(saved) KText("profile_edit.st.saved","txt.common.saved")
    when(app.error) {
        "txt.profile.name_taken"->KText("profile_edit.st.taken","txt.profile.name_taken")
        "txt.profile.name_invalid"->KText("profile_edit.st.invalid","txt.profile.name_invalid")
        "txt.profile.upload_failed"->KText("profile_edit.st.upload_failed","txt.profile.upload_failed")
    }
    KButton("profile_edit.act.back","txt.common.back"){app.screen="settings"}
}

@Composable internal fun StreetIcon(app:AccountApp,pick:()->Unit) {
    var data by remember {mutableStateOf<JSONObject?>(null)}
    LaunchedEffect(Unit){data=app.readData("street_icon_get")}
    KText("street_icon.note","txt.icon.pool_note")
    Text(TextCatalog.get("txt.icon.today"))
    Photo(app,"street_icon.today","street-icons",data?.optString("today_path"),data?.optString("today_version"))
    Photo(app,"street_icon.mine","street-icons",data?.optString("contribution_path"),data?.optString("contribution_version"))
    if(app.busy) CircularProgressIndicator(Modifier.testTag("street_icon.st.uploading"))
    if(app.error!=null) KText("street_icon.st.failed","txt.profile.upload_failed")
    KButton("street_icon.act.replace","txt.icon.replace",!app.busy){pick()}
    KButton("street_icon.act.back","txt.common.back"){app.screen="settings"}
}

@Composable internal fun Links(app:AccountApp,settings:Boolean) {
    val context=LocalContext.current
    LaunchedEffect(settings) { if(app.policy==null) app.policy=app.readData("policy_get") }
    fun open(url:String?) {
        if(url!=null && Uri.parse(url).scheme=="https") runCatching { context.startActivity(Intent(Intent.ACTION_VIEW,Uri.parse(url))) }
            .onFailure { app.error="txt.common.failed" }
    }
    KButton(if(settings)"settings.act.terms" else "consent.act.terms","txt.settings.terms",app.policy!=null){open(app.policy?.optString("terms_url"))}
    KButton(if(settings)"settings.act.privacy" else "consent.act.privacy","txt.settings.privacy",app.policy!=null){open(app.policy?.optString("privacy_url"))}
    if(settings) KButton("settings.act.support","txt.settings.support"){open("https://hello.dreamcloud.sh/support/")}
}

@Composable internal fun Inbox(app:AccountApp,openPin:(JSONObject)->Unit) {
    val scope=rememberCoroutineScope()
    val context=LocalContext.current
    var detail by remember { mutableStateOf<JSONObject?>(null) }
    KText("inbox.title","txt.inbox.title")
    if(!context.getSystemService(android.app.NotificationManager::class.java).areNotificationsEnabled())
        KButton("inbox.act.enable_push","txt.inbox.enable_push_button"){
            context.startActivity(Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(android.provider.Settings.EXTRA_APP_PACKAGE,context.packageName))
        }
    fun label(item:JSONObject):String {
        val key="txt.notice."+item.optString("kind")
        return if(key in TextCatalog.keys()) TextCatalog.get(key,mapOf("名前" to item.optJSONObject("actor")?.optString("name").orEmpty())) else TextCatalog.get("txt.inbox.title")
    }
    val item=detail
    if(item!=null) {
        Text(label(item),Modifier.testTag("inbox_detail.text"))
        if(!item.isNull("pin_body")) Text(item.getString("pin_body"),Modifier.testTag("inbox_detail.pin_body"))
        if(!item.isNull("pin_id") || !item.isNull("message_id")) KButton("inbox_detail.act.open_target","txt.inbox.open_target") {
            if(!item.isNull("pin_id")) scope.launch {
                app.readData("pin_get",JSONObject().put("id",item.getString("pin_id")))?.let(openPin)
            } else app.screen="map"
        }
        KButton("inbox_detail.act.ack","txt.inbox.ack",!app.busy){scope.launch{app.acknowledge(item.getString("id"));detail=null}}
        KButton("inbox_detail.act.back","txt.common.back"){detail=null}
    } else {
        if(app.notifications.isEmpty() && !app.reading) KText("inbox.st.empty","txt.inbox.empty")
        for((day,items) in app.notifications.groupBy { it.optString("created_at").take(10) }) {
            Text(day,Modifier.testTag("inbox.day_heading"))
            for(notice in items) TextButton(modifier=Modifier.testTag("inbox.items.row.act.open"),onClick={detail=notice}) {
                Photo(app,"inbox.items.row.icon","avatars",notice.optJSONObject("actor")?.optString("avatar_path"))
                Column {
                    Text(label(notice),Modifier.testTag("inbox.items.row.text"))
                    Text(notice.optString("created_at").drop(11).take(5),Modifier.testTag("inbox.items.row.time"))
                }
            }
        }
    }
}
