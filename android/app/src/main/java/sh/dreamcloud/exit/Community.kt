package sh.dreamcloud.exit

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import sh.dreamcloud.exit.core.*

internal fun JSONArray?.objects():List<JSONObject> = if(this==null) emptyList() else (0 until length()).mapNotNull(::optJSONObject)
internal fun JSONObject.people(key:String)=optJSONArray(key).objects()
internal fun JSONObject.sizeAt(key:String)=optJSONObject("counts")?.optInt(key) ?: people(key).size
internal fun JSONObject.attendance():String {
    val arrived=1+sizeAt("arrived")
    return if(isNull("capacity")) arrived.toString() else "$arrived/"+optInt("capacity")
}

@Composable internal fun PersonChip(person:JSONObject?,open:(JSONObject)->Unit) {
    if(person==null || person.isNull("name")) KText("cmp.person_chip.st.withdrawn","txt.common.withdrawn_person")
    else TextButton(modifier=Modifier.testTag("cmp.person_chip"),onClick={open(person)}) { Text(person.getString("name")) }
}

@Composable private fun Faces(app:AccountApp,rows:List<JSONObject>) {
    Row(Modifier.testTag("cmp.avatar_stack"),horizontalArrangement=Arrangement.spacedBy((-12).dp)) {
        for(person in rows.take(3)) Box(Modifier.size(36.dp)) {
            Photo(app,null,"avatars",person.optString("avatar_path"),person.optString("avatar_version"))
        }
        if(rows.size>3) Text("+"+(rows.size-3),Modifier.testTag("cmp.avatar_stack.more"))
    }
}

internal data class ReportTarget(val kind:String,val id:String,val label:String,val image:String?=null,val version:String?=null)

@OptIn(ExperimentalMaterial3Api::class)
@Composable internal fun SafetySheet(app:AccountApp,person:JSONObject?,target:ReportTarget?,close:()->Unit,report:(ReportTarget)->Unit) {
    val scope=rememberCoroutineScope()
    var block by remember { mutableStateOf(false) }
    ModalBottomSheet(onDismissRequest=close,sheetState=rememberModalBottomSheetState(skipPartiallyExpanded=true)) {
        Column(Modifier.padding(16.dp).verticalScroll(rememberScrollState())) {
            if(target!=null) {
                var reason by remember { mutableStateOf("") }
                var description by remember { mutableStateOf("") }
                var sent by remember { mutableStateOf(false) }
                var failed by remember { mutableStateOf(false) }
                KText("report.title","txt.report.title")
                Text(target.label,Modifier.testTag("report.target"))
                if(target.image!=null) Photo(app,"report.act.target_image",if(target.kind=="avatar") "avatars" else "street-icons",target.image,target.version)
                if(sent) KText("report.st.sent","txt.report.sent")
                else {
                    KButton("report.act.reason.spam","txt.report.reason_spam",reason!="spam"){reason="spam"}
                    KButton("report.act.reason.harassment","txt.report.reason_harassment",reason!="harassment"){reason="harassment"}
                    KButton("report.act.reason.other","txt.report.reason_other",reason!="other"){reason="other"}
                    OutlinedTextField(description,{if(it.codePointCount(0,it.length)<=1000) description=it},
                        Modifier.testTag("report.act.description"),label={Text(TextCatalog.get("txt.report.description_placeholder"))})
                    KText("report.privacy_note","txt.report.privacy_note")
                    KButton("report.act.send","txt.report.send",reason.isNotEmpty() && !app.busy) {
                        val args=JSONObject().put("target_kind",target.kind).put("target_id",target.id)
                            .put("reason",reason).put("description",description)
                        target.version?.let { args.put("version",it) }
                        scope.launch { sent=app.perform("report_create",args); failed=!sent }
                    }
                    if(failed && app.error=="txt.common.rate_limited") KText("report.st.rate_limited","txt.common.rate_limited")
                    else if(failed) KText("report.st.failed","txt.report.failed")
                }
            } else if(person!=null && !person.isNull("id")) {
                val id=person.getString("id")
                val name=person.optString("name")
                Text(name,Modifier.testTag("person.name"))
                Photo(app,"person.avatar","avatars",person.optString("avatar_path"),person.optString("avatar_version"))
                KButton("person.act.block","txt.block.block"){block=true}
                if(!person.isNull("avatar_version")) KButton("person.act.report","txt.report.report"){
                    report(ReportTarget("avatar",id,name,person.optString("avatar_path"),person.getString("avatar_version")))
                }
                if(block) ConfirmAction("txt.block.confirm",{block=false}){
                    block=false
                    scope.launch { if(app.perform("block_set",JSONObject().put("id",id).put("blocked",true))) {
                        close(); if(app.screen=="map") app.refreshMap() else app.refreshHome()
                    } }
                }
            } else KText("person.st.gone","txt.err.not_found")
            TextButton(onClick=close){Text(TextCatalog.get("txt.common.close"))}
        }
    }
}

@Composable internal fun HomeRow(app:AccountApp,pin:JSONObject,open:()->Unit,locate:()->Unit,person:(JSONObject)->Unit) {
    Column {
        Box(Modifier.testTag("home.pins.row.host")) { PersonChip(pin.optJSONObject("host"),person) }
        TextButton(modifier=Modifier.testTag("home.pins.row.act.open"),onClick=open) {
            Text(pin.optString("body"),Modifier.testTag("home.pins.row.body"))
        }
        Row(verticalAlignment=Alignment.CenterVertically) {
            Text(pin.attendance(),Modifier.testTag("home.pins.row.counts"))
            Box(Modifier.testTag("home.pins.row.arrived")) { Faces(app,pin.people("arrived")) }
            when(pin.optString("my_state")) {
                "planned" -> KText("home.pins.row.my_state","txt.pin.state_planned")
                "arrived" -> KText("home.pins.row.my_state","txt.pin.state_arrived")
                "host" -> KText("home.pins.row.my_state","txt.pin.host_mark")
            }
            KButton("home.pins.row.act.locate","txt.home.locate",pin.has("place")){locate()}
        }
    }
}

@Composable internal fun PinDetails(app:AccountApp,pin:JSONObject,person:(JSONObject)->Unit) {
    var expanded by remember { mutableStateOf(false) }
    Box(Modifier.testTag("pin.host")) { PersonChip(pin.optJSONObject("host"),person) }
    Text(pin.attendance(),Modifier.testTag("pin.counts"))
    Text(pin.optString("expires_at"),Modifier.testTag("pin.expires"))
    if(pin.optBoolean("recruiting")) KText("pin.recruiting_badge","txt.pin.recruiting")
    TextButton(modifier=Modifier.testTag("pin.act.expand"),onClick={expanded=!expanded}) {
        Text(TextCatalog.get("txt.pin.arrived_heading"))
    }
    if(expanded) Column(Modifier.testTag("pin.st.expanded")) {
        Column(Modifier.testTag("pin.arrived_list")) {
            Text(TextCatalog.get("txt.pin.host_mark"))
            PersonChip(pin.optJSONObject("host"),person)
            for(row in pin.people("arrived")) PersonChip(row,person)
        }
        Column(Modifier.testTag("pin.planned_list")) {
            Text(TextCatalog.get("txt.pin.planned_heading"))
            for(row in pin.people("planned")) PersonChip(row,person)
        }
    }
    if(pin.optString("my_state")=="host") {
        val scope=rememberCoroutineScope()
        Toggle("pin.act.recruit_switch","txt.pin.recruit_label",pin.optBoolean("recruiting")){value->
            scope.launch {
                val args=JSONObject().put("id",pin.getString("id")).put("version",pin.get("version")).put("recruiting",value)
                if(app.perform("pin_edit",args)) { app.refreshHome(); app.refreshMap("pin") }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable internal fun MapItems(app:AccountApp,select:(JSONObject)->Unit,report:(ReportTarget)->Unit) {
    var expanded by remember { mutableStateOf<JSONObject?>(null) }
    val view=LocalView.current
    val groups=app.mapPresence?.people("groups").orEmpty()
    val pins=app.mapPins?.people("pins").orEmpty()
    if(groups.isNotEmpty()) LazyRow(Modifier.testTag("map.presence_groups")) {
        items(groups.size){index->
            val group=groups[index]
            val members=group.people("members")
            val opacity=PresencePolicy.groupOpacity(members.mapNotNull { runCatching { Instant.parse(it.getString("expires_at")) }.getOrNull() },Instant.now())
            if(opacity>0) Row(Modifier.testTag("cmp.presence_group").combinedClickable(
                onClick={feedback(view,Feedback.PIN)},onLongClick={expanded=group})) {
                Row(Modifier.testTag("cmp.presence_group.opacity").alpha(opacity.toFloat())) {
                    Text(TextCatalog.get("txt.map.presence_label",mapOf("人数" to members.size.toString())),Modifier.testTag("cmp.presence_group.label"))
                    Row(Modifier.testTag("cmp.presence_group.icons")) {
                        for(icon in members.take(3)) Box(Modifier.size(32.dp)) {
                            Photo(app,null,"street-icons",icon.optString("icon_path"),icon.optString("icon_version"))
                        }
                    }
                }
            }
        }
    }
    expanded?.let { group ->
        AlertDialog(onDismissRequest={expanded=null},modifier=Modifier.testTag("map.st.presence_expanded"),
            text={Column(Modifier.verticalScroll(rememberScrollState())) {
                for(icon in group.people("members")) Row(Modifier.testTag("map.presence_icons.row")) {
                    Photo(app,null,"street-icons",icon.optString("icon_path"),icon.optString("icon_version"))
                    if(!icon.isNull("icon_id") && !icon.isNull("icon_version"))
                        KButton("map.presence_icons.row.act.report","txt.report.report"){
                            expanded=null
                            report(ReportTarget("street_icon",icon.getString("icon_id"),TextCatalog.get("txt.report.target_street_icon"),
                                icon.optString("icon_path"),icon.getString("icon_version")))
                        }
                }
            }},confirmButton={TextButton(onClick={expanded=null}){Text(TextCatalog.get("txt.common.close"))}})
    }
    if(pins.isNotEmpty()) LazyRow(Modifier.testTag("map.pins")) {
        items(pins.size){index->
            val pin=pins[index]
            val host=pin.optJSONObject("host")
            Row(Modifier.testTag("cmp.pin_marker").clickable { feedback(view,Feedback.PIN);select(pin) }.padding(6.dp)) {
                Box(Modifier.size(40.dp)){Photo(app,"cmp.pin_marker.photo","avatars",host?.optString("avatar_path"))}
                Column(Modifier.width(150.dp).testTag(if(pin.optBoolean("recruiting")) "cmp.pin_marker.st.recruiting" else "cmp.pin_marker.st.plain")) {
                    Text(host?.optString("name").orEmpty(),Modifier.testTag("cmp.pin_marker.header"),maxLines=1)
                    Text(pin.optString("body"),Modifier.testTag("cmp.pin_marker.bubble"),maxLines=1)
                }
                Box(Modifier.testTag("cmp.pin_marker.arrived")){ Faces(app,pin.people("arrived")) }
            }
        }
    }
}
