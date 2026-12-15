package sh.dreamcloud.exit

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.res.painterResource
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.time.Instant

@Composable internal fun Tabs(app:AccountApp) {
    NavigationBar(Modifier.testTag("cmp.tab_bar")) {
        for ((screen,icon) in listOf("home" to android.R.drawable.ic_menu_view,"map" to android.R.drawable.ic_menu_mapmode,
            "inbox" to android.R.drawable.ic_dialog_email,"settings" to android.R.drawable.ic_menu_preferences)) {
            NavigationBarItem(selected=app.screen==screen,onClick={app.screen=screen},icon={
                BadgedBox(badge={
                    if(screen=="inbox" && app.notifications.isNotEmpty()) Badge(Modifier.testTag("cmp.tab_bar.inbox_badge")) {
                        Text(app.notifications.size.toString())
                    }
                }) { Icon(painterResource(icon),TextCatalog.get("txt.tab."+screen)) }
            })
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable internal fun ChatRow(app:AccountApp,message:JSONObject,person:(JSONObject)->Unit,report:(ReportTarget)->Unit) {
    var open by remember { mutableStateOf(false) }
    val scope=rememberCoroutineScope()
    val author=message.optJSONObject("author")
    val arrival=message.optString("kind")=="arrival"
    val mine=message.optBoolean("mine")
    val body=message.optString("body")
    Column(Modifier.fillMaxWidth().testTag(when {
        arrival->"map.chat.messages.row.st.arrival"
        mine->"map.chat.messages.row.st.mine"
        else->"map.chat.messages.row.st.post"
    })) {
        Row {
            if(arrival) Text(TextCatalog.get("txt.chat.arrival_format",mapOf("名前" to author?.optString("name").orEmpty())))
            else if(author!=null) Box(Modifier.testTag("map.chat.messages.row.author")) {PersonChip(author,person)}
            if(!message.isNull("level_since")) {
                val seconds=Instant.now().epochSecond-Instant.parse(message.getString("level_since")).epochSecond
                Text(TextCatalog.get("txt.chat.level_format",mapOf("数" to (1+seconds.coerceAtLeast(0)/1800).toString())),Modifier.testTag("map.chat.messages.row.level"))
            }
            Text(message.optString("created_at").drop(11).take(5),Modifier.testTag("map.chat.messages.row.time"))
        }
        if(!arrival) Box(Modifier.testTag("map.chat.messages.row.act.long_press")
            .combinedClickable(onClick={},onLongClick={open=true})) {
            Text(body,Modifier.testTag("map.chat.messages.row.body"))
            DropdownMenu(expanded=open,onDismissRequest={open=false}) {
                if(mine) DropdownMenuItem(text={Text(TextCatalog.get("txt.common.delete"))},onClick={
                    open=false
                    scope.launch { if(app.perform("chat_delete",JSONObject().put("id",message.getString("id")))) app.refreshMap("chat") }
                }) else {
                    DropdownMenuItem(text={Text(TextCatalog.get("txt.report.report"))},onClick={
                        open=false;report(ReportTarget("message",message.getString("id"),body))
                    })
                    if(author!=null) DropdownMenuItem(text={Text(TextCatalog.get("txt.block.block"))},onClick={open=false;person(author)})
                }
            }
        }
    }
}

@Composable internal fun ColumnScope.Messages(app:AccountApp,person:(JSONObject)->Unit,report:(ReportTarget)->Unit) {
    val list=rememberLazyListState()
    val scope=rememberCoroutineScope()
    val scrolling=list.isScrollInProgress
    if(list.firstVisibleItemIndex>0) KButton("map.chat.act.jump_latest","txt.chat.jump_latest") {scope.launch{list.scrollToItem(0)}}
    val messages=app.mapMessages.asReversed()
    LazyColumn(Modifier.weight(if(scrolling) 2f else 0.75f).fillMaxWidth()
        .then(if(scrolling) Modifier.testTag("map.st.chat_expanded") else Modifier),state=list,reverseLayout=true) {
        if(messages.isEmpty()) item { KText("map.chat.st.empty","txt.chat.empty") }
        itemsIndexed(messages,key={index,item->item.optString("id",index.toString())}) { _, message -> ChatRow(app,message,person,report) }
        if(app.hasOlder && messages.isNotEmpty()) item {
            KButton("map.chat.act.load_older","txt.common.next",!app.reading){ scope.launch { app.olderMessages() } }
        }
    }
}
