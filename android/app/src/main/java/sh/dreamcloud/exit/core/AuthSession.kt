package sh.dreamcloud.exit.core

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONObject
import java.security.KeyStore
import java.time.Instant
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

data class Credentials(
    val accessToken: String,
    val refreshToken: String,
    val expiresAt: Long,
    val userId: UUID,
    val sessionId: UUID,
    val review: Boolean,
) {
    companion object {
        fun parse(value: JSONObject, review: Boolean): Credentials {
            try {
                val access = value.getString("access_token")
                val claims = JSONObject(String(Base64.decode(access.split('.')[1], Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING)))
                return Credentials(access, value.getString("refresh_token"), value.getLong("expires_at"),
                    UUID.fromString(value.getJSONObject("user").getString("id")), UUID.fromString(claims.getString("session_id")), review)
            } catch (_: Exception) { throw ClientFailure("invalid_response") }
        }
    }
    fun toJson() = JSONObject().put("access_token", accessToken).put("refresh_token", refreshToken)
        .put("expires_at", expiresAt).put("user_id", userId.toString()).put("session_id", sessionId.toString())
}

interface CredentialStore {
    fun read(): Credentials?
    fun write(value: Credentials)
    fun remove()
}

/** Only ciphertext is persisted. The AES key is non-exportable and bound to this device. */
class KeystoreCredentials(context: Context) : CredentialStore {
    private val prefs = context.getSharedPreferences("credentials", Context.MODE_PRIVATE)
    private val alias = "sh.dreamcloud.exit.credentials"
    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        return generator.generateKey()
    }
    override fun read(): Credentials? {
        val encoded = prefs.getString("value", null) ?: return null
        try {
            val bytes = Base64.decode(encoded, Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
            val value = JSONObject(String(cipher.doFinal(bytes.copyOfRange(12, bytes.size))))
            return Credentials(value.getString("access_token"), value.getString("refresh_token"), value.getLong("expires_at"),
                UUID.fromString(value.getString("user_id")), UUID.fromString(value.getString("session_id")), false)
        } catch (_: Exception) { throw ClientFailure("storage") }
    }
    override fun write(value: Credentials) {
        if (value.review) throw ClientFailure("storage")
        try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, key())
            val encoded = Base64.encodeToString(cipher.iv + cipher.doFinal(value.toJson().toString().toByteArray()), Base64.NO_WRAP)
            if (!prefs.edit().putString("value", encoded).commit()) throw ClientFailure("storage")
        } catch (_: Exception) { throw ClientFailure("storage") }
    }
    override fun remove() { if (!prefs.edit().remove("value").commit()) throw ClientFailure("storage") }
}

class AuthSession(private val transport: Transport, private val store: CredentialStore, private val nowSeconds: () -> Long = { Instant.now().epochSecond }) {
    private var credentials: Credentials? = store.read()
    var generation: UUID = UUID.randomUUID(); private set
    @Synchronized fun current(): Credentials? = credentials
    @Synchronized fun install(value: Credentials) {
        if (value.review) store.remove() else store.write(value)
        credentials = value; generation = UUID.randomUUID()
    }
    @Synchronized fun clear() { store.remove(); credentials = null; generation = UUID.randomUUID() }
    @Synchronized fun beginIdentityChange(): UUID { generation = UUID.randomUUID(); return generation }
    @Synchronized fun authorize(forceRefresh: Boolean = false): String {
        val old = credentials ?: throw ApiFailure("unauthorized")
        if (forceRefresh || old.expiresAt - nowSeconds() < DeviceRules.refreshLeadSeconds) {
            val result = transport.request("auth/v1/token?grant_type=refresh_token", JSONObject().put("refresh_token", old.refreshToken))
            val next = Credentials.parse(result, old.review)
            if (next.userId != old.userId || next.sessionId != old.sessionId) throw ClientFailure("stale_session")
            if (!next.review) store.write(next)
            credentials = next
        }
        return credentials!!.accessToken
    }
    fun sendCode(email: String) { transport.request("auth/v1/otp", JSONObject().put("email", email).put("create_user", true)) }
    fun login(email: String, code: String) {
        val expected = beginIdentityChange()
        val result = transport.request("auth/v1/verify", JSONObject().put("email", email).put("token", code).put("type", "email"))
        if (generation != expected) throw ClientFailure("stale_session")
        install(Credentials.parse(result, false))
    }
    fun loginReview(email: String, password: String) {
        val expected = beginIdentityChange()
        val result = transport.request("auth/v1/token?grant_type=password", JSONObject().put("email", email).put("password", password))
        if (generation != expected) throw ClientFailure("stale_session")
        install(Credentials.parse(result, true))
    }
    fun user() = transport.request("auth/v1/user", null, authorize(), "GET")
    fun changeEmail(email: String) { transport.request("auth/v1/user", JSONObject().put("email", email), authorize(), "PUT") }
    fun verifyEmailChange(email: String, code: String) {
        val result = transport.request("auth/v1/verify", JSONObject().put("email", email).put("token", code).put("type", "email_change"), authorize())
        if (result.has("access_token")) {
            val next = Credentials.parse(result, current()?.review ?: false)
            if (next.userId != current()?.userId) throw ClientFailure("stale_session")
            if (next.sessionId == current()?.sessionId) install(next)
        }
    }
    fun serverLogout() { transport.request("auth/v1/logout?scope=local", JSONObject(), authorize()) }
}
