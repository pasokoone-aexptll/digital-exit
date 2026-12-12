package sh.dreamcloud.exit.core

import java.time.Instant

object PresencePolicy {
    const val lifetimeSeconds = 600L
    const val fullSeconds = 300L
    const val pollSeconds = 30L
    fun opacity(expiresAt: Instant, now: Instant): Double {
        val remaining = expiresAt.epochSecond - now.epochSecond
        return when {
            remaining <= 0 -> 0.0
            remaining >= lifetimeSeconds - fullSeconds -> 1.0
            else -> 0.3 + 0.7 * remaining / fullSeconds
        }
    }
    fun groupOpacity(expires: List<Instant>, now: Instant) = expires.maxOfOrNull { opacity(it, now) } ?: 0.0
}

class PresencePoller {
    private var lastMillis: Long? = null
    fun shouldFetch(visible: Boolean, nowMillis: Long): Boolean {
        if (!visible) return false
        val last = lastMillis
        if (last == null || nowMillis - last >= PresencePolicy.pollSeconds * 1000) { lastMillis = nowMillis; return true }
        return false
    }
}
