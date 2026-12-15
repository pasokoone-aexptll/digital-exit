package sh.dreamcloud.exit.core

import androidx.compose.runtime.*
import org.json.JSONObject

/** Codes are never retained. After process death the server supplies the pending address. */
class EmailChange(private val user: () -> JSONObject, private val send: (String) -> Unit,
                  private val verify: (String,String) -> Unit) {
    var current by mutableStateOf(""); private set
    var target by mutableStateOf("")
    var step by mutableStateOf(""); private set
    private var resumeAt = ""
    fun load() {
        val response = user()
        current = response.getString("email")
        val pending = if (response.isNull("new_email")) "" else response.optString("new_email")
        if (target != pending) resumeAt = ""
        target = pending
        step = if (pending.isBlank()) "" else "pending"
    }
    fun begin() { step = resumeAt.ifBlank { "new_email" } }
    fun cancel() { step = ""; target = ""; resumeAt = "" }
    fun submit(code: String) {
        when (step) {
            "new_email" -> { send(target.trim()); target = target.trim(); step = "code_current" }
            "code_current", "code_new" -> {
                require(code.matches(Regex("[0-9]{6}")))
                verify(if (step == "code_current") current else target, code)
                if (step == "code_current") step = "code_new"
                else {
                    val email = user().getString("email")
                    if (!email.equals(target,true)) throw ClientFailure("invalid_response")
                    current = email; target = ""; step = "done"
                }
            }
            else -> throw ClientFailure("invalid_input")
        }
        resumeAt = if (step.startsWith("code_")) step else ""
    }
}
