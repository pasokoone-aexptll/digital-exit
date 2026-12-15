package sh.dreamcloud.exit

import android.annotation.SuppressLint
import android.content.Context
import android.location.*
import android.os.Bundle
import android.os.Looper
import android.os.SystemClock
import kotlinx.coroutines.*
import kotlin.coroutines.resume

internal fun freshFix(ageMillis: Long) = ageMillis in 0..15000

internal suspend fun locateOnce(source: suspend () -> Location?, deadline: Long = 20000): Location? =
    withTimeoutOrNull(deadline) { source() }

@SuppressLint("MissingPermission")
internal suspend fun currentFix(context: Context): Location? = suspendCancellableCoroutine { continuation ->
    val manager = context.getSystemService(LocationManager::class.java)
    val listener = object: LocationListener {
        override fun onLocationChanged(location: Location) {
            if (freshFix(SystemClock.elapsedRealtime() - location.elapsedRealtimeNanos/1000000) && continuation.isActive) {
                manager.removeUpdates(this)
                continuation.resume(location)
            }
        }
        override fun onProviderDisabled(provider: String) {}
        override fun onProviderEnabled(provider: String) {}
        @Deprecated("Legacy callback")
        override fun onStatusChanged(provider:String?,status:Int,extras:Bundle?) {}
    }
    continuation.invokeOnCancellation { manager.removeUpdates(listener) }
    try {
        for (provider in listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)) {
            if (manager.isProviderEnabled(provider) && continuation.isActive)
                manager.requestLocationUpdates(provider,0L,0f,listener,Looper.getMainLooper())
        }
    } catch (_: SecurityException) {
        manager.removeUpdates(listener)
        if (continuation.isActive) continuation.resume(null)
    }
}

internal enum class Feedback { PIN, ENTERED, PLACED }
internal fun feedback(view: android.view.View, event: Feedback) {
    view.performHapticFeedback(if (event == Feedback.PIN) android.view.HapticFeedbackConstants.CLOCK_TICK
        else if (android.os.Build.VERSION.SDK_INT >= 30) android.view.HapticFeedbackConstants.CONFIRM
        else android.view.HapticFeedbackConstants.LONG_PRESS)
}
