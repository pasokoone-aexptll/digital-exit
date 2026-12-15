package sh.dreamcloud.exit

import android.content.Context
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import androidx.core.app.NotificationCompat
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

internal object PushEvents {
    val changes = kotlinx.coroutines.flow.MutableSharedFlow<String>(extraBufferCapacity=4)
    fun shouldAsk(screen:String,asked:Boolean,configured:Boolean)=configured && !asked && screen=="home"
    fun mapToast(kind:String?)=if(kind=="pin_changed") "txt.map.pin_changed" else null
    fun destination(context:Context)=Intent(context,MainActivity::class.java).putExtra("destination","inbox")
        .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    fun notification(context:Context,text:String):android.app.Notification {
        val manager=context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel("notices",TextCatalog.get("txt.tab.inbox"),NotificationManager.IMPORTANCE_HIGH))
        val pending=PendingIntent.getActivity(context,1,destination(context),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        return NotificationCompat.Builder(context,"notices")
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(context.applicationInfo.loadLabel(context.packageManager))
            .setContentText(text).setContentIntent(pending).setAutoCancel(true)
            .setDefaults(NotificationCompat.DEFAULT_SOUND).setPriority(NotificationCompat.PRIORITY_HIGH).build()
    }
    fun reconcile(api:sh.dreamcloud.exit.core.StreetCalling,allowed:Boolean,register:()->Unit) {
        if(allowed) register() else api.call("push_registration",org.json.JSONObject().put("action","remove"))
    }
    fun route(request:String?, current:String) = if(request=="inbox" &&
        current !in setOf("launch","welcome","review_login","auth_email","auth_code","consent","invite_scan",
            "invite_checking","setup_name","setup_avatar","setup_icon","blocked_access","welcome_done")) "inbox" else current
}

class ExitMessagingService : FirebaseMessagingService() {
    override fun onMessageReceived(message: RemoteMessage) {
        PushEvents.mapToast(message.data["kind"])?.let { PushEvents.changes.tryEmit(it) }
        val manager=getSystemService(NotificationManager::class.java)
        val notification=PushEvents.notification(this,message.notification?.body ?: TextCatalog.get("txt.tab.inbox"))
        if (android.os.Build.VERSION.SDK_INT < 33 || checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) == android.content.pm.PackageManager.PERMISSION_GRANTED)
            manager.notify(message.messageId?.hashCode() ?: System.currentTimeMillis().toInt(), notification)
    }
}
