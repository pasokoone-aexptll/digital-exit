package sh.dreamcloud.exit.core

import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONObject
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit

enum class SignalKind { PIN, CHAT, NOTIFICATION, VISIBILITY, ACCOUNT }
sealed interface SignalEvent {
    data object Connected : SignalEvent
    data class Changed(val kind: SignalKind) : SignalEvent
    data object Disconnected : SignalEvent
}

object SignalEnvelope {
    fun change(text: String, streetTopic: String, userTopic: String): SignalKind? {
        val value = runCatching { JSONObject(text) }.getOrNull() ?: return null
        if (value.optString("event") != "broadcast") return null
        val body = value.optJSONObject("payload") ?: return null
        if (body.optString("type") != "broadcast" || body.optString("event") != "changed") return null
        val change = body.optJSONObject("payload") ?: return null
        if (change.optString("type") != "changed" || change.length() != 2) return null
        val kind = when (change.optString("what")) {
            "pin" -> SignalKind.PIN
            "chat" -> SignalKind.CHAT
            "notification" -> SignalKind.NOTIFICATION
            "visibility" -> SignalKind.VISIBILITY
            "account" -> SignalKind.ACCOUNT
            else -> return null
        }
        return when (value.optString("topic")) {
            streetTopic -> kind.takeIf { it == SignalKind.PIN || it == SignalKind.CHAT }
            userTopic -> kind.takeIf { it != SignalKind.PIN && it != SignalKind.CHAT }
            else -> null
        }
    }
}

/** Foreground-only Supabase Broadcast. All signals trigger reads through the normal API. */
class RealtimeSignals(
    private val baseUrl: String,
    private val publicKey: String,
    streetId: String,
    userId: String,
    private val token: () -> String,
    private val event: (SignalEvent) -> Unit,
) {
    private val streetTopic = "realtime:street:${streetId.lowercase()}"
    private val userTopic = "realtime:user:${userId.lowercase()}"
    private val client = OkHttpClient.Builder().readTimeout(0, TimeUnit.MILLISECONDS).build()
    private val executor = Executors.newSingleThreadScheduledExecutor()
    @Volatile var phase="idle"; private set
    @Volatile private var socket: WebSocket? = null
    private var heartbeat: ScheduledFuture<*>? = null
    private var reconnect: ScheduledFuture<*>? = null
    private var active = false
    private var generation = 0
    private var attempts = 0
    private var reference = 0
    private var joins = mutableMapOf<String, String>()
    private var joined = mutableSetOf<String>()
    @Synchronized fun start() {
        if (active) return
        active = true; generation++
        connect(generation)
    }
    @Synchronized fun stop() {
        active = false; generation++
        reconnect?.cancel(false); heartbeat?.cancel(false)
        socket?.close(1000, null); socket = null
        joined.clear()
    }
    @Synchronized fun connected() = active && socket != null && joined.size == 2
    fun close() { stop(); executor.shutdownNow(); client.dispatcher.executorService.shutdown() }
    private fun connect(id: Int) {
        executor.execute {
            if (!current(id)) return@execute
            try {
                phase="authorizing"
                val access = token()
                val url = baseUrl.trimEnd('/') + "/realtime/v1/websocket?vsn=1.0.0&apikey=" +
                    java.net.URLEncoder.encode(publicKey,"UTF-8")
                val request = Request.Builder().url(url).build()
                phase="connecting"
                client.newWebSocket(request, object : WebSocketListener() {
                    override fun onOpen(webSocket: WebSocket, response: Response) {
                        if (!current(id)) { webSocket.close(1000, null); return }
                        synchronized(this@RealtimeSignals) {
                            phase="joining"; socket = webSocket; joined.clear(); joins.clear()
                            for (topic in listOf(streetTopic, userTopic)) {
                                val payload = JSONObject().put("access_token", access).put("config", JSONObject()
                                    .put("private", true).put("broadcast", JSONObject().put("ack", false).put("self", false))
                                    .put("presence", JSONObject().put("enabled", false)).put("postgres_changes", org.json.JSONArray()))
                                joins[topic] = send(webSocket, topic, "phx_join", payload)
                            }
                        }
                        executor.schedule({ if (current(id) && joined.size < 2) webSocket.cancel() }, 12, TimeUnit.SECONDS)
                    }
                    override fun onMessage(webSocket: WebSocket, text: String) {
                        if (!current(id) || webSocket !== socket) return
                        val value = runCatching { JSONObject(text) }.getOrNull() ?: return
                        val topic = value.optString("topic")
                        when (value.optString("event")) {
                            "phx_reply" -> if (joins[topic] == value.optString("ref")) {
                                if (value.optJSONObject("payload")?.optString("status") != "ok") { phase="join_rejected"; webSocket.cancel(); return }
                                synchronized(this@RealtimeSignals) { joined.add(topic) }
                                if (joined.size == 2 && heartbeat?.isCancelled != false) {
                                    phase="ready"; attempts = 0; event(SignalEvent.Connected)
                                    heartbeat?.cancel(false)
                                    heartbeat = executor.scheduleAtFixedRate({
                                        try {
                                            val fresh = token()
                                            for (name in listOf(streetTopic, userTopic)) send(webSocket, name, "access_token", JSONObject().put("access_token", fresh))
                                            send(webSocket, "phoenix", "heartbeat", JSONObject())
                                        } catch (_: Exception) { webSocket.cancel() }
                                    }, 25, 25, TimeUnit.SECONDS)
                                }
                            }
                            "phx_error", "phx_close" -> webSocket.cancel()
                            else -> SignalEnvelope.change(text, streetTopic, userTopic)?.let { kind ->
                                if (joined.contains(topic)) event(SignalEvent.Changed(kind))
                            }
                        }
                    }
                    override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) { if(current(id)) phase="failed:"+t.javaClass.simpleName+":"+response?.code; failed(id) }
                    override fun onClosed(webSocket: WebSocket, code: Int, reason: String) { failed(id) }
                })
            } catch (ex: Exception) { phase="connect:"+ex.javaClass.simpleName; failed(id) }
        }
    }
    @Synchronized private fun failed(id: Int) {
        if (!current(id) || reconnect?.isDone == false) return
        heartbeat?.cancel(false); heartbeat = null; socket = null; joined.clear()
        event(SignalEvent.Disconnected)
        val delay = intArrayOf(1, 2, 5, 10)[attempts.coerceAtMost(3)]
        attempts++
        reconnect = executor.schedule({ connect(id) }, delay.toLong(), TimeUnit.SECONDS)
    }
    @Synchronized private fun current(id: Int) = active && generation == id
    @Synchronized private fun send(socket: WebSocket, topic: String, name: String, payload: JSONObject): String {
        val ref = (++reference).toString()
        socket.send(JSONObject().put("topic", topic).put("event", name).put("ref", ref).put("payload", payload).toString())
        return ref
    }
}
