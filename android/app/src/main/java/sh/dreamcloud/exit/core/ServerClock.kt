package sh.dreamcloud.exit.core

import android.os.SystemClock
import org.json.JSONObject
import java.time.Instant
import kotlin.math.abs

class ServerClock(
    private val elapsedMillis: () -> Long = { SystemClock.elapsedRealtime() },
    private val wallMillis: () -> Long = { System.currentTimeMillis() },
) {
    private data class Anchor(val serverMillis: Long, val elapsedMillis: Long, val wallMillis: Long)
    private var anchor: Anchor? = null
    fun invalidate() { anchor = null }
    fun needsSynchronization(): Boolean {
        val a = anchor ?: return true
        val elapsed = elapsedMillis() - a.elapsedMillis
        return elapsed < 0 || elapsed >= DeviceRules.clockIntervalMillis || abs(wallMillis() - a.wallMillis - elapsed) >= DeviceRules.clockDriftMillis
    }
    fun now(): Instant {
        if (needsSynchronization()) throw ClientFailure("offline")
        val a = anchor!!
        return Instant.ofEpochMilli(a.serverMillis + elapsedMillis() - a.elapsedMillis)
    }
    fun synchronize(api: StreetCalling) {
        anchor = null
        var best: Pair<Long, Anchor>? = null
        repeat(DeviceRules.clockSamples) {
            val before = elapsedMillis()
            val response = try { api.call("time") } catch (_: Exception) { return@repeat }
            val after = elapsedMillis()
            val roundTrip = after - before
            val server = try { Instant.parse(response.getString("server_time")) } catch (_: Exception) { return@repeat }
            if (roundTrip !in 0..DeviceRules.maximumRoundTripMillis) return@repeat
            val candidate = Anchor(server.toEpochMilli() + roundTrip / 2, after, wallMillis())
            if (best == null || roundTrip < best!!.first) best = roundTrip to candidate
        }
        anchor = best?.second ?: throw ClientFailure("offline")
    }
}
