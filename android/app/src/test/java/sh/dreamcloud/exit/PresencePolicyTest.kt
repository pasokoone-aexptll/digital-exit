package sh.dreamcloud.exit

import org.junit.Assert.*
import org.junit.Test
import sh.dreamcloud.exit.core.*
import java.time.Instant

class PresencePolicyTest {
    @Test fun opacityAtBoundariesAndFreshestMember() {
        val now = Instant.parse("2026-12-13T00:00:00Z")
        assertEquals(1.0, PresencePolicy.opacity(now.plusSeconds(600), now), 0.0001)
        assertEquals(1.0, PresencePolicy.opacity(now.plusSeconds(300), now), 0.0001)
        assertEquals(0.65, PresencePolicy.opacity(now.plusSeconds(150), now), 0.0001)
        assertEquals(0.0, PresencePolicy.opacity(now, now), 0.0001)
        assertEquals(1.0, PresencePolicy.groupOpacity(listOf(now.plusSeconds(150), now.plusSeconds(600)), now), 0.0001)
    }
    @Test fun onlyVisibleMapPollsEveryThirtySeconds() {
        val poller = PresencePoller()
        assertFalse(poller.shouldFetch(false, 0))
        assertTrue(poller.shouldFetch(true, 0))
        assertFalse(poller.shouldFetch(false, 31000))
        assertFalse(poller.shouldFetch(true, 29999))
        assertTrue(poller.shouldFetch(true, 30000))
    }
}
