package sh.dreamcloud.exit

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import sh.dreamcloud.exit.core.*

class MapRepositoryTest {
    @Test fun presenceOnlyPollsVisibleMapAndSignalsOnlyRefreshOtherData() {
        val calls = mutableListOf<String>()
        val api = object : StreetCalling {
            override fun call(operation: String, payload: JSONObject): JSONObject {
                calls.add(operation)
                return JSONObject()
            }
        }
        val map = MapRepository(api)
        map.refresh(false, 0)
        assertTrue(calls.isEmpty())
        map.refresh(true, 0)
        assertEquals(listOf("street_get", "presence_get", "pin_list", "chat_list"), calls)
        calls.clear(); map.refresh(true, 1000, "chat")
        assertEquals(listOf("chat_list"), calls)
        calls.clear(); map.refresh(true, 30000, "pin")
        assertEquals(listOf("pin_list"), calls)
        calls.clear(); map.refresh(true, 30000)
        assertEquals(listOf("presence_get", "pin_list", "chat_list"), calls)
    }
}
