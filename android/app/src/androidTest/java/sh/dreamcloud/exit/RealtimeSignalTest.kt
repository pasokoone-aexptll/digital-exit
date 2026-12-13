package sh.dreamcloud.exit

import org.junit.Assert.*
import org.junit.Test
import sh.dreamcloud.exit.core.SignalEnvelope
import sh.dreamcloud.exit.core.SignalKind

class RealtimeSignalTest {
    private val street = "realtime:street:11111111-1111-1111-1111-111111111111"
    private val user = "realtime:user:22222222-2222-2222-2222-222222222222"
    private fun frame(topic: String, what: String, extra: String = "") =
        """{"topic":"$topic","event":"broadcast","payload":{"type":"broadcast","event":"changed","payload":{"type":"changed","what":"$what"$extra}}}"""
    @Test fun acceptsOnlyExpectedTopicAndKind() {
        assertEquals(SignalKind.PIN, SignalEnvelope.change(frame(street, "pin"), street, user))
        assertEquals(SignalKind.ACCOUNT, SignalEnvelope.change(frame(user, "account"), street, user))
        assertNull(SignalEnvelope.change(frame(user, "pin"), street, user))
        assertNull(SignalEnvelope.change(frame(street, "account"), street, user))
        assertNull(SignalEnvelope.change(frame("realtime:street:other", "chat"), street, user))
    }
    @Test fun ignoresMalformedAndPersonalPayload() {
        assertNull(SignalEnvelope.change("broken", street, user))
        assertNull(SignalEnvelope.change(frame(street, "chat", ",\"body\":\"private\""), street, user))
        assertNull(SignalEnvelope.change(frame(street, "presence"), street, user))
    }
}
