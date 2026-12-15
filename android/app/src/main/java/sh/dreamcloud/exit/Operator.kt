package sh.dreamcloud.exit

import android.app.Activity
import android.nfc.NfcAdapter
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.*
import org.json.JSONArray
import org.json.JSONObject
import org.maplibre.android.geometry.LatLng
import sh.dreamcloud.exit.core.*

@Composable internal fun Operator(app:AccountApp) {
    if (!app.operator) return
    val scope=rememberCoroutineScope()
    val page=app.screen
    var selected by remember(page) { mutableStateOf<JSONObject?>(null) }
    var query by remember(page) { mutableStateOf("") }
    var input by remember(page,selected) { mutableStateOf("") }
    var closed by remember { mutableStateOf(false) }
    var pending by remember { mutableStateOf<Pair<String,()->Unit>?>(null) }
    var data by remember(page) { mutableStateOf(JSONObject()) }
    var preview by remember(page) { mutableStateOf<JSONObject?>(null) }
    var ids by remember(page) { mutableStateOf(setOf<String>()) }
    var placing by remember { mutableStateOf(false) }
    var writer by remember { mutableStateOf(false) }
    var point by remember { mutableStateOf<LatLng?>(null) }
    var add by remember { mutableStateOf(setOf<String>()) }
    var remove by remember { mutableStateOf(setOf<String>()) }
    fun load() {
        val op=when(page) {
            "op_filter"->"op_filter_words"
            "op_policy"->"policy_get"
            "op_home"->return
            else->page
        }
        val args=JSONObject()
        if(page=="op_reports") args.put("state",if(closed) "closed" else "open")
        if(page=="op_members" && query.isNotBlank()) args.put("query",query)
        scope.launch { app.readData(op,args)?.let { data=it } }
    }
    LaunchedEffect(page,closed) { load() }
    fun change(op:String,args:JSONObject,question:String="txt.common.done") {
        pending=question to {
            scope.launch {
                if(app.perform(op,args)) {
                    selected=null; preview=null; ids=emptySet(); add=emptySet(); remove=emptySet(); input=""; load()
                }
            }
        }
    }
    pending?.let { item -> ConfirmAction(item.first,{pending=null}) { pending=null; item.second() } }
    fun back() {
        when {
            placing -> placing=false
            selected!=null -> selected=null
            else -> app.screen=if(page=="op_home") "settings" else "op_home"
        }
    }
    androidx.activity.compose.BackHandler { back() }
    TextButton(onClick=::back) { Text(TextCatalog.get("txt.common.back")) }
    val row=selected
    val id=row?.optString("id").orEmpty()
    fun target()=JSONObject().put("id",id)
    if(placing) {
        Box(Modifier.height(350.dp).fillMaxWidth(),contentAlignment=Alignment.Center) {
            MapSurface(app.mapStreet,onCenter={point=it})
            Text("＋",style=MaterialTheme.typography.headlineLarge)
        }
        KButton("op_place.act.done","txt.op.place_done",point!=null) {
            placing=false
            if(id.isNotBlank()) change("op_sticker_move",target().put("place",point!!.json()),"txt.op.sticker_move")
        }
        KButton("op_place.act.back","txt.common.back") { placing=false; point=null }
        return
    }
    if(row!=null) {
        when(page) {
            "op_stickers" -> {
                if(id.isEmpty()) {
                    OutlinedTextField(input,{input=it},Modifier.testTag("op_sticker_new.act.name"),label={Text(TextCatalog.get("txt.op.sticker_name"))})
                    KButton("op_sticker_new.act.place","txt.op.sticker_place"){placing=true}
                    KButton("op_sticker_new.act.create","txt.op.sticker_register",point!=null && input.isNotBlank()) {
                        change("sticker_create",JSONObject().put("name",input).put("place",point!!.json()),"txt.op.sticker_register")
                    }
                    return
                }
                val state=row.getString("state")
                Text(row.optString("name"))
                KText(when(state) {
                    "registered"->"op_sticker.st.registered"
                    "verified_locked"->"op_sticker.st.verified_locked"
                    "installed"->"op_sticker.st.installed"
                    "published"->"op_sticker.st.published"
                    "suspended"->"op_sticker.st.suspended"
                    else->"op_sticker.st.replaced"
                },"txt.op.sticker_state_"+state)
                if(state=="registered") KButton("op_sticker.act.write","txt.op.sticker_write"){writer=true}
                if(writer) WriteDialog(app,row) { writer=false; selected=null; load() }
                if(state=="verified_locked") KButton("op_sticker.act.installed","txt.op.sticker_installed") {
                    change("op_sticker_step",target().put("step","installed"),"txt.op.sticker_installed")
                }
                if(state !in setOf("suspended","replaced")) {
                    KButton("op_sticker.act.move","txt.op.sticker_move"){placing=true}
                    KButton("op_sticker.act.replace","txt.op.sticker_replace"){change("op_sticker_replace",target(),"txt.op.sticker_replace_confirm")}
                    KButton("op_sticker.act.suspend","txt.op.sticker_suspend"){change("op_sticker_suspend",target(),"txt.op.sticker_suspend_confirm")}
                }
                KButton("op_sticker.act.delete","txt.op.sticker_delete"){change("op_sticker_delete",target(),"txt.op.sticker_delete_confirm")}
            }
            "op_members" -> {
                val member=row.getJSONObject("person")
                fun person()=JSONObject().put("id",member.getString("id"))
                val suspended=row.optString("status")=="suspended"
                Text(member.optString("name"))
                KButton("op_member.act.suspend",if(suspended) "txt.op.unsuspend" else "txt.op.suspend") {
                    change("op_member_suspend",person().put("suspended",!suspended),if(suspended) "txt.op.unsuspend_confirm" else "txt.op.suspend_confirm")
                }
                OutlinedTextField(input,{input=it},label={Text(TextCatalog.get("txt.op.restrict_until"))})
                KButton("op_member.act.restrict",if(input.isBlank()) "txt.op.unrestrict" else "txt.op.restrict",
                    input.isBlank() || runCatching { java.time.Instant.parse(input) }.isSuccess) {
                    change("op_member_restrict",person().put("until",if(input.isBlank()) JSONObject.NULL else input),"txt.op.restrict")
                }
                var limit by remember(row) { mutableStateOf(row.optInt("weekly_limit").toString()) }
                var paused by remember(row) { mutableStateOf(row.optBoolean("invite_paused")) }
                OutlinedTextField(limit,{limit=it},label={Text(TextCatalog.get("txt.op.invite_limit"))})
                Row { Checkbox(paused,{paused=it}); Text(TextCatalog.get("txt.op.invite_pause")) }
                KButton("op_member.act.invite_policy","txt.common.save",limit.toIntOrNull()!=null) {
                    change("op_invite_policy",person().put("weekly_limit",limit.toInt()).put("paused",paused),"txt.common.save")
                }
            }
            "op_reports" -> {
                Text(row.optJSONObject("reporter")?.optString("name").orEmpty(),Modifier.testTag("op_report.reporter"))
                Text(row.optJSONObject("target_person")?.optString("name").orEmpty(),Modifier.testTag("op_report.target_person"))
                Text(row.optString("evidence"),Modifier.testTag("op_report.evidence"))
                if(!closed) {
                    val report=JSONObject().put("report_id",id)
                    when(row.getString("target_kind")) {
                        "message"->KButton("op_report.act.delete_message","txt.op.delete_message"){change("op_message_delete",report,"txt.op.delete_message")}
                        "pin"->KButton("op_report.act.delete_pin","txt.op.delete_pin"){change("op_pin_delete",report,"txt.op.delete_pin")}
                        else->KButton("op_report.act.hide_image","txt.op.hide_image"){change("op_image_hide",report,"txt.op.hide_image")}
                    }
                    KButton("op_report.act.resolve_handled","txt.op.resolve_handled"){change("op_report_resolve",target().put("resolution","handled"),"txt.op.resolve_handled")}
                    KButton("op_report.act.resolve_no_action","txt.op.resolve_no_action"){change("op_report_resolve",target().put("resolution","no_action"),"txt.op.resolve_no_action")}
                }
            }
        }
        return
    }
    when(page) {
        "op_home" -> {
            KButton("op_home.act.members","txt.op.home_members"){app.screen="op_members"}
            KButton("op_home.act.invites","txt.op.home_invites"){app.screen="op_invites"}
            KButton("op_home.act.reports","txt.op.home_reports"){app.screen="op_reports"}
            KButton("op_home.act.stickers","txt.op.home_stickers"){app.screen="op_stickers"}
            KButton("op_home.act.filter","txt.op.home_filter"){app.screen="op_filter"}
            KButton("op_home.act.policy","txt.op.home_policy"){app.screen="op_policy"}
        }
        "op_policy" -> {
            Text(data.optString("version"),Modifier.testTag("op_policy.current_version"))
            OutlinedTextField(input,{input=it},Modifier.testTag("op_policy.act.new_version"),label={Text(TextCatalog.get("txt.op.policy_new_version"))})
            KButton("op_policy.act.raise","txt.op.policy_raise",input.isNotBlank()) {
                change("op_policy_raise",JSONObject().put("version",input),"txt.op.policy_raise_confirm")
            }
        }
        "op_filter" -> {
            val words=data.optJSONArray("words") ?: JSONArray()
            for(word in ((0 until words.length()).map(words::getString)+add).distinct().filterNot(remove::contains)) {
                Row { Text(word,Modifier.testTag("op_filter.words.row"))
                    KButton("op_filter.words.row.act.remove","txt.common.delete"){ if(word in add) add-=word else remove+=word }
                }
            }
            OutlinedTextField(input,{input=it},label={Text(TextCatalog.get("txt.op.filter_add"))})
            KButton("op_filter.act.add","txt.op.filter_add",input.isNotBlank()){add+=input.trim(); remove-=input.trim(); input=""}
            KButton("op_filter.act.save","txt.op.filter_save",add.isNotEmpty() || remove.isNotEmpty()){
                change("op_filter_words_set",JSONObject().put("add",JSONArray(add.toList())).put("remove",JSONArray(remove.toList())),"txt.op.filter_save")
            }
        }
        "op_stickers" -> {
            LaunchedEffect(Unit){ app.refreshMap() }
            KButton("op_stickers.act.create","txt.op.sticker_create"){point=null; selected=JSONObject()}
            Box(Modifier.height(220.dp).testTag("op_stickers.area_map")) { MapSurface(preview ?: app.mapStreet) }
            Text(TextCatalog.get("txt.op.area_select_note"))
            KButton("op_stickers.act.preview_area","txt.op.area_preview",ids.size>=3){
                val snapshot=ids
                scope.launch { val area=app.readData("op_area_preview",JSONObject().put("ids",JSONArray(snapshot.toList())))
                    if(ids==snapshot) preview=area }
            }
            KButton("op_stickers.act.publish_area","txt.op.area_publish",preview!=null){
                change("op_area_publish",JSONObject().put("ids",JSONArray(ids.toList())),"txt.op.area_publish_confirm")
            }
        }
        "op_members" -> {
            OutlinedTextField(query,{query=it},label={Text(TextCatalog.get("txt.op.members_search"))})
            KButton("op_members.act.search","txt.op.members_search"){load()}
        }
        "op_reports" -> KButton("op_reports.act.filter",if(closed) "txt.op.reports_open" else "txt.op.reports_closed"){closed=!closed}
    }
    val rows=data.optJSONArray(page.removePrefix("op_")) ?: return
    for(i in 0 until rows.length()) {
        val item=rows.getJSONObject(i)
        val uid=item.optString("id")
        when(page) {
            "op_members" -> TextButton(modifier=Modifier.testTag("op_members.list.row"),onClick={selected=item}) { Text(item.getJSONObject("person").optString("name")) }
            "op_stickers" -> Row {
                TextButton(modifier=Modifier.testTag("op_stickers.list.row"),onClick={selected=item}) { Text(item.optString("name")) }
                if(item.optString("state") in setOf("installed","published")) Checkbox(uid in ids,{
                    ids=if(it) ids+uid else ids-uid; preview=null
                },Modifier.testTag("op_stickers.list.row.act.select"))
            }
            "op_invites" -> Row {
                Text(item.optJSONObject("issuer")?.optString("name").orEmpty(),Modifier.testTag("op_invites.list.row"))
                if(item.optString("state")=="usable") KButton("op_invites.list.row.act.disable","txt.op.invite_disable"){
                    change("op_invite_disable",JSONObject().put("id",uid),"txt.op.invite_disable")
                }
            }
            "op_reports" -> TextButton(modifier=Modifier.testTag("op_reports.list.row"),onClick={
                scope.launch { selected=app.readData("op_report_get",JSONObject().put("id",uid)) }
            }) { Text(item.optString("reason")) }
        }
    }
}

private fun LatLng.json()=JSONObject().put("lat",latitude).put("lon",longitude)

@Composable private fun WriteDialog(app:AccountApp,row:JSONObject,finish:()->Unit) {
    val activity=androidx.activity.compose.LocalActivity.current ?: return
    val scope=rememberCoroutineScope()
    var result by remember { mutableStateOf("txt.op.write_guide") }
    var working by remember { mutableStateOf(false) }
    DisposableEffect(row) {
        val adapter=NfcAdapter.getDefaultAdapter(activity)
        val once=java.util.concurrent.atomic.AtomicBoolean()
        if(adapter?.isEnabled==true) adapter.enableReaderMode(activity,{ tag ->
            if(once.compareAndSet(false,true)) scope.launch {
                working=true
                result=try {
                    val ok=withContext(Dispatchers.IO) {
                        verifySticker(AndroidWritableSticker(tag),row.getString("id"),row.getString("sticker_id"),app::reportLocked)
                    }
                    if(ok) "txt.op.write_done" else "txt.op.write_mismatch"
                } catch (_:ClientFailure) { "txt.common.offline_write" }
                  catch (_:Exception) { "txt.op.write_locked" }
                working=false
            }
        },NfcAdapter.FLAG_READER_NFC_A or NfcAdapter.FLAG_READER_NFC_B or NfcAdapter.FLAG_READER_NFC_F or NfcAdapter.FLAG_READER_NFC_V,null)
        else result="txt.op.write_locked"
        onDispose { adapter?.disableReaderMode(activity) }
    }
    AlertDialog(onDismissRequest={if(!working) finish()},title={Text(TextCatalog.get(result))},
        confirmButton={TextButton(enabled=!working,onClick=finish){ Text(TextCatalog.get("txt.common.close")) }})
}
