package sh.dreamcloud.exit

import org.junit.Assert.assertEquals
import org.junit.Test
import sh.dreamcloud.exit.core.AuthCodeTimer

class AuthCodeTimerTest {
    @Test fun resendBoundaryIsSixtySecondsAfterSend() {
        assertEquals(0, AuthCodeTimer.remainingSeconds(0, 10_000))
        assertEquals(60, AuthCodeTimer.remainingSeconds(1_000, 1_000))
        assertEquals(1, AuthCodeTimer.remainingSeconds(1_000, 60_999))
        assertEquals(0, AuthCodeTimer.remainingSeconds(1_000, 61_000))
    }
}
