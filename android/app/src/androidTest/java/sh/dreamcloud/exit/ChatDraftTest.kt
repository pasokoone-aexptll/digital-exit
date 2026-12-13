package sh.dreamcloud.exit

import org.junit.Test
import org.junit.Assert.*
import sh.dreamcloud.exit.core.ChatDraft

class ChatDraftTest {
    @Test fun atSignSelectionAndRemoval() {
        val draft = ChatDraft("hello @")
        assertEquals("", draft.query)
        val selected = draft.select("one","Anna")
        assertEquals("hello @Anna",selected.payload().getString("body"))
        assertEquals("one",selected.payload().getJSONArray("mentions").getString(0))
        assertNull(selected.query)
        assertEquals(0,selected.edit("hello").payload().getJSONArray("mentions").length())
    }
}
