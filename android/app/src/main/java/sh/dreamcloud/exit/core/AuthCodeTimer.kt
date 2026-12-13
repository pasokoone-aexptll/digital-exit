package sh.dreamcloud.exit.core

object AuthCodeTimer {
    const val RESEND_MILLIS = 60_000L
    fun remainingSeconds(sentAtMillis: Long, nowMillis: Long): Int {
        if (sentAtMillis == 0L) return 0
        val left = (RESEND_MILLIS - (nowMillis - sentAtMillis)).coerceAtLeast(0L)
        return ((left + 999L) / 1000L).toInt()
    }
}
