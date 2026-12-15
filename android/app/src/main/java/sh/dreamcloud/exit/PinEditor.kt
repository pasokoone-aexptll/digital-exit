package sh.dreamcloud.exit

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.json.JSONObject
import org.maplibre.android.geometry.LatLng
import sh.dreamcloud.exit.core.*

internal fun validPlace(street: JSONObject?, position: LatLng?): Boolean {
    val area = street?.optJSONArray("area") ?: return false
    if (position == null || area.length()<3) return false
    val polygon = (0 until area.length()).map {
        val point=area.getJSONObject(it)
        StreetProjection.project(GeoCoordinate(point.getDouble("lat"),point.getDouble("lon")))
    }
    return StreetArea.signedDistance(StreetProjection.project(GeoCoordinate(position.latitude,position.longitude)),polygon)>=0
}

@Composable internal fun ConfirmAction(key:String, dismiss:()->Unit, confirm:()->Unit) {
    AlertDialog(modifier=Modifier.testTag("cmp.confirm_dialog"),onDismissRequest=dismiss,
        title={ Text(TextCatalog.get(key)) },
        confirmButton={ TextButton(onClick=confirm) { Text(TextCatalog.get("txt.common.done")) } },
        dismissButton={ TextButton(onClick=dismiss) { Text(TextCatalog.get("txt.common.cancel")) } })
}

@Composable private fun Stepper(minus:String,plus:String,value:String,expand:String,display:String,
                               index:Int,range:IntRange,change:(Int)->Unit) {
    var expanded by remember { mutableStateOf(false) }
    Row(verticalAlignment=Alignment.CenterVertically) {
        TextButton(modifier=Modifier.testTag(minus),onClick={change(index-1)},enabled=index>range.first) { Text("−") }
        TextButton(modifier=Modifier.testTag(expand),onClick={expanded=!expanded}) { Text(display,Modifier.testTag(value)) }
        TextButton(modifier=Modifier.testTag(plus),onClick={change(index+1)},enabled=index<range.last) { Text("+") }
    }
    if(expanded) Slider(value=index.toFloat(), onValueChange={ change(kotlin.math.round(it).toInt()) },
        valueRange=range.first.toFloat()..range.last.toFloat(),steps=range.last-range.first-1)
}

@Composable internal fun Toggle(tag:String,key:String,value:Boolean,change:(Boolean)->Unit) {
    Row(verticalAlignment=Alignment.CenterVertically) {
        Text(TextCatalog.get(key),Modifier.weight(1f))
        Switch(value,change,Modifier.testTag(tag))
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable internal fun PinEditor(app:AccountApp,pin:JSONObject,finish:(Boolean)->Unit) {
    val scope=rememberCoroutineScope()
    val view=LocalView.current
    val existing=pin.has("id")
    var body by remember { mutableStateOf(pin.optString("body")) }
    var limited by remember { mutableStateOf(!pin.isNull("capacity")) }
    var capacity by remember { mutableIntStateOf(pin.optInt("capacity",12)) }
    var timed by remember { mutableStateOf(false) }
    var recruiting by remember { mutableStateOf(pin.optBoolean("recruiting")) }
    var duration by remember { mutableIntStateOf(0) }
    var choosing by remember { mutableStateOf(false) }
    var expanded by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    var place by remember { mutableStateOf(pin.optJSONObject("place")) }
    val durations=listOf(15,30,60,180,360,720,1440)
    val entered=body.trim()
    val valid=entered.codePointCount(0,entered.length) in 4..500 && entered.none { it.isISOControl() && it !in "\n\t" }
    if (choosing) {
        var center by remember { mutableStateOf<LatLng?>(null) }
        androidx.compose.ui.window.Dialog(onDismissRequest={choosing=false}) {
            Surface { Column {
                KText("pin_place.guide","txt.pin.place_guide")
                Box(Modifier.height(360.dp).testTag("pin_place.map"),contentAlignment=Alignment.Center) {
                    MapSurface(app.mapStreet,onCenter={center=it})
                    Text("＋",style=MaterialTheme.typography.headlineLarge)
                }
                val inside=validPlace(app.mapStreet,center)
                if (!inside) KText("pin_place.st.outside","txt.pin.place_outside")
                KButton("pin_place.act.done","txt.common.done",inside) {
                    place=JSONObject().put("lat",center!!.latitude).put("lon",center!!.longitude)
                    feedback(view,Feedback.PLACED); choosing=false
                }
            } }
        }
        return
    }
    fun save() {
        val payload=JSONObject().put("body",entered).put("place",place).put("recruiting",recruiting)
        if (recruiting) payload.put("capacity",if(limited) capacity else JSONObject.NULL)
        if(existing) payload.put("id",pin.getString("id")).put("version",pin.get("version"))
        else payload.put("duration_min",if(timed) durations[duration] else 1440)
        scope.launch { if(app.savePin(if(existing) "pin_edit" else "pin_create",payload)) finish(true) }
    }
    if(deleting) ConfirmAction(if(recruiting) "txt.pin.delete_confirm" else "txt.pin.delete_confirm_plain",
        {deleting=false}) {
        deleting=false
        scope.launch { if(app.savePin("pin_delete",JSONObject().put("id",pin.getString("id")))) finish(true) }
    }
    ModalBottomSheet(onDismissRequest={finish(false)},sheetState=rememberModalBottomSheetState(skipPartiallyExpanded=true)) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(16.dp)) {
            KText("pin_edit.title",if(existing) "txt.pin.edit_title" else "txt.pin.create_title")
            OutlinedTextField(body,{body=it},Modifier.testTag("pin_edit.act.body"),
                label={ Text(TextCatalog.get("txt.pin.body_placeholder")) })
            if (!valid && body.isNotEmpty()) KText("pin_edit.st.invalid","txt.pin.body_required")
            if(existing) KText("pin_edit.duration_fixed","txt.pin.duration_fixed")
            else {
                Toggle("pin_edit.act.duration_switch","txt.pin.duration_label",timed){timed=it}
                if(timed) Stepper("pin_edit.act.duration_minus","pin_edit.act.duration_plus","pin_edit.duration_value",
                    "pin_edit.act.duration_expand",TextCatalog.get("txt.pin.duration_"+listOf("15m","30m","1h","3h","6h","12h","24h")[duration]),
                    duration,durations.indices){duration=it}
            }
            Toggle("pin_edit.act.recruit_switch","txt.pin.recruit_label",recruiting){recruiting=it}
            if(recruiting) {
                Toggle("pin_edit.act.capacity_switch","txt.pin.capacity_label",limited){limited=it}
                if(limited) Stepper("pin_edit.act.capacity_minus","pin_edit.act.capacity_plus","pin_edit.capacity_value",
                    "pin_edit.act.capacity_expand",capacity.toString(),capacity,1..100){capacity=it}
            }
            val available=app.mapStreet?.optJSONArray("area")?.length()?.let { it>=3 } == true
            if (!available) KText("pin_edit.st.area_unpublished","txt.map.area_unpublished")
            KButton("pin_edit.act.place","txt.pin.change_map",available){choosing=true}
            if(place!=null) Box(Modifier.height(140.dp).testTag("pin_edit.preview")) {
                MapSurface(app.mapStreet,pins=JSONObject().put("pins",org.json.JSONArray().put(JSONObject().put("place",place))))
            }
            KButton("pin_edit.act.expand","txt.pin.create_title"){expanded=!expanded}
            if(expanded) Column(Modifier.testTag("pin_edit.st.expanded")) {
                Text(TextCatalog.get("txt.pin.limits_note").replaceFirst("（数）","8").replaceFirst("（数）","2"),
                    Modifier.testTag("pin_edit.limits_note"))
            }
            if(app.busy) CircularProgressIndicator(Modifier.testTag("pin_edit.st.saving"))
            app.error?.let { key -> KText(when(key) {
                "txt.common.offline_write"->"pin_edit.st.offline"
                "txt.common.restricted"->"pin_edit.st.restricted"
                "txt.err.active_limit"->"pin_edit.st.active_limit"
                "txt.err.daily_limit"->"pin_edit.st.daily_limit"
                "txt.err.recruit_limit"->"pin_edit.st.recruit_limit"
                "txt.err.version_conflict"->"pin_edit.st.version_conflict"
                else->"pin_edit.st.invalid"
            },key) }
            KButton("pin_edit.act.save",if(existing) "txt.common.save" else "txt.pin.create",
                valid && place!=null && !app.busy && available){save()}
            if(existing) KButton("pin_edit.act.delete","txt.pin.delete",!app.busy){deleting=true}
            KButton("pin_edit.act.close","txt.common.close"){finish(false)}
        }
    }
}
