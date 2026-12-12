package sh.dreamcloud.exit.core

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.IBinder
import androidx.core.content.ContextCompat
import sh.dreamcloud.exit.TextCatalog

object VisitLocationEvents { @Volatile var listener: ((Location) -> Unit)? = null }

class VisitLocationService : Service(), LocationListener {
    private lateinit var manager: LocationManager
    override fun onBind(intent: android.content.Intent?): IBinder? = null
    override fun onCreate() {
        super.onCreate()
        manager = getSystemService(LocationManager::class.java)
        val channel = NotificationChannel("visit_location", TextCatalog.get("txt.state.observing"), NotificationManager.IMPORTANCE_LOW)
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }
    override fun onStartCommand(intent: android.content.Intent?, flags: Int, startId: Int): Int {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            stopSelf(); return START_NOT_STICKY
        }
        val notification = Notification.Builder(this, "visit_location")
            .setContentTitle(TextCatalog.get("txt.state.observing"))
            .setSmallIcon(android.R.drawable.ic_menu_mylocation).setOngoing(true).build()
        startForeground(40, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
        try {
            if (manager.isProviderEnabled(LocationManager.GPS_PROVIDER)) manager.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000, 0f, this)
            if (manager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)) manager.requestLocationUpdates(LocationManager.NETWORK_PROVIDER, 1000, 0f, this)
        } catch (_: SecurityException) { stopSelf() }
        return START_NOT_STICKY
    }
    override fun onLocationChanged(location: Location) { VisitLocationEvents.listener?.invoke(location) }
    override fun onDestroy() { manager.removeUpdates(this); super.onDestroy() }
}
