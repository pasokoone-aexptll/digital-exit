package sh.dreamcloud.exit.core

import org.json.JSONArray
import org.json.JSONObject

data class ChatDraft(val text: String = "", val people: Map<String,String> = emptyMap()) {
    val query get() = text.substringAfterLast('@', " ").takeIf {
        it.none(Char::isWhitespace) && it.codePointCount(0,it.length) <= 10
    }
    fun edit(next: String) = ChatDraft(next, people.filterValues { "@$it" in next })
    fun select(id: String, name: String): ChatDraft {
        if (query == null || (people.size >= 5 && id !in people)) return this
        return ChatDraft(text.substringBeforeLast('@') + "@$name ", people + (id to name))
    }
    fun payload() = JSONObject().put("body",text.trim()).put("mentions",JSONArray(people.keys.toList()))
}
