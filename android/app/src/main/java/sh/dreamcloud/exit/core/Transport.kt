package sh.dreamcloud.exit.core

import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

object DeviceRules {
    const val payloadLimit = 16384
    const val errorWordLimit = 60
    const val timeoutMillis = 12000
    const val refreshLeadSeconds = 60L
    const val clockSamples = 3
    const val maximumRoundTripMillis = 2000L
    const val clockIntervalMillis = 15 * 60 * 1000L
    const val clockDriftMillis = 2000L
}

class ApiFailure(val word: String, val status: Int? = null, val authCode: String? = null) : Exception(word) {
    companion object {
        fun fromResponse(status: Int, value: JSONObject, auth: Boolean = false): ApiFailure {
            val candidate = value.optString(if (auth) "error_code" else "message")
            val code = if (candidate.length in 1..DeviceRules.errorWordLimit && candidate.all { it in 'a'..'z' || it == '_' }) candidate else "request_failed"
            return ApiFailure(if (status == 401) "unauthorized" else code, status, if (auth) code else null)
        }
    }
}

class ClientFailure(val reason: String) : Exception(reason)

class Transport(private val baseUrl: String, private val publicKey: String) {
    init {
        val parsed = URL(baseUrl)
        require(parsed.protocol == "http" || parsed.protocol == "https")
        require(publicKey.isNotBlank())
        // This client creates no HTTP cache; clear any process-wide cache set by another library.
        java.net.ResponseCache.setDefault(null)
    }

    fun request(path: String, body: JSONObject? = JSONObject(), token: String? = null, method: String = "POST"): JSONObject {
        // Callers pass a relative fixed path. Neither the URL nor the body is logged.
        require(!path.startsWith("/") && !path.contains(".."))
        val connection = (URL(baseUrl.trimEnd('/') + "/" + path).openConnection() as HttpURLConnection)
        try {
            connection.requestMethod = method
            connection.connectTimeout = DeviceRules.timeoutMillis
            connection.readTimeout = DeviceRules.timeoutMillis
            connection.useCaches = false
            connection.setRequestProperty("Cache-Control", "no-store")
            connection.setRequestProperty("apikey", publicKey)
            connection.setRequestProperty("Content-Type", "application/json")
            if (token != null) connection.setRequestProperty("Authorization", "Bearer $token")
            if (method != "GET") {
                connection.doOutput = true
                connection.outputStream.use { it.write((body ?: JSONObject()).toString().toByteArray(Charsets.UTF_8)) }
            }
            val status = connection.responseCode
            val bytes = (if (status in 200..299) connection.inputStream else connection.errorStream)?.use { it.readBytes() } ?: byteArrayOf()
            val value = try { if (bytes.isEmpty()) JSONObject() else JSONObject(bytes.toString(Charsets.UTF_8)) } catch (_: Exception) { JSONObject() }
            if (status !in 200..299) throw ApiFailure.fromResponse(status, value, path.startsWith("auth/v1/"))
            if (bytes.isNotEmpty() && value.length() == 0 && bytes.toString(Charsets.UTF_8).trim() != "{}") throw ClientFailure("invalid_response")
            return value
        } catch (failure: ApiFailure) {
            throw failure
        } catch (failure: ClientFailure) {
            throw failure
        } catch (_: java.io.IOException) {
            throw ClientFailure("offline")
        } finally {
            connection.disconnect()
        }
    }
    fun image(bucket:String,path:String,token:String):android.graphics.Bitmap? {
        require(bucket in setOf("avatars","street-icons") && path.matches(Regex("[a-zA-Z0-9_./-]+")) && ".." !in path)
        val connection=URL(baseUrl.trimEnd('/')+"/storage/v1/object/authenticated/$bucket/$path").openConnection() as HttpURLConnection
        try {
            connection.useCaches=false
            connection.instanceFollowRedirects=false
            connection.connectTimeout=DeviceRules.timeoutMillis
            connection.readTimeout=DeviceRules.timeoutMillis
            connection.setRequestProperty("Cache-Control","no-store")
            connection.setRequestProperty("apikey",publicKey)
            connection.setRequestProperty("Authorization","Bearer $token")
            if(connection.responseCode!=200) return null
            return connection.inputStream.use { android.graphics.BitmapFactory.decodeStream(it) }
        } finally { connection.disconnect() }
    }

    fun uploadJpeg(bucket: String, path: String, data: ByteArray, token: String) {
        require(bucket in setOf("avatars", "street-icons") && !path.contains("..") && !path.startsWith("/"))
        val connection = URL(baseUrl.trimEnd('/') + "/storage/v1/object/$bucket/$path").openConnection() as HttpURLConnection
        try {
            connection.requestMethod = "POST"
            connection.connectTimeout = DeviceRules.timeoutMillis
            connection.readTimeout = DeviceRules.timeoutMillis
            connection.useCaches = false
            connection.doOutput = true
            connection.setRequestProperty("apikey", publicKey)
            connection.setRequestProperty("Authorization", "Bearer $token")
            connection.setRequestProperty("Content-Type", "image/jpeg")
            connection.setRequestProperty("x-upsert", "true")
            connection.outputStream.use { it.write(data) }
            if (connection.responseCode !in 200..299) throw ApiFailure("request_failed", connection.responseCode)
        } catch (failure: ApiFailure) { throw failure }
        catch (_: java.io.IOException) { throw ClientFailure("offline") }
        finally { connection.disconnect() }
    }
}

interface StreetCalling { fun call(operation: String, payload: JSONObject = JSONObject()): JSONObject }

class ConnectionState {
    @Volatile var offline: Boolean = false
        private set
    fun markOffline() { offline = true }
    fun markOnline() { offline = false }
    val stateKey: String? get() = if (offline) "st.offline" else null
    val writeMessageKey: String? get() = if (offline) "txt.common.offline_write" else null
}

class StreetClient(private val transport: Transport, private val auth: AuthSession, private val connection: ConnectionState = ConnectionState()) : StreetCalling {
    override fun call(operation: String, payload: JSONObject): JSONObject {
        if (payload.toString().toByteArray(Charsets.UTF_8).size > DeviceRules.payloadLimit) throw ApiFailure("invalid_input")
        val generation = auth.generation
        val session = auth.current()?.sessionId ?: throw ApiFailure("unauthorized")
        fun execute(token: String) = transport.request("rest/v1/rpc/street_api", JSONObject().put("operation", operation).put("payload", payload), token)
        val first = try { auth.authorize() } catch (failure: ClientFailure) {
            if (failure.reason == "offline") connection.markOffline()
            throw failure
        }
        if (auth.generation != generation || auth.current()?.sessionId != session) throw ClientFailure("stale_session")
        val result = try {
            try { execute(first) } catch (failure: ApiFailure) {
                if (failure.word != "unauthorized") throw failure
                val refreshed = try { auth.authorize(forceRefresh = true) } catch (_: Exception) {
                    if (auth.generation == generation) auth.clear()
                    throw ClientFailure("stale_session")
                }
                try { execute(refreshed) } catch (second: ApiFailure) {
                    if (second.word == "unauthorized" && auth.generation == generation) {
                        auth.clear(); throw ClientFailure("stale_session")
                    }
                    throw second
                }
            }
        } catch (failure: ClientFailure) {
            if (failure.reason == "offline") connection.markOffline()
            throw failure
        }
        if (auth.generation != generation) throw ClientFailure("stale_session")
        connection.markOnline()
        return result
    }
}
