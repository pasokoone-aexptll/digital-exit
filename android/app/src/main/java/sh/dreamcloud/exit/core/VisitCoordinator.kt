package sh.dreamcloud.exit.core

import org.json.JSONObject
import java.time.Instant
import java.util.UUID

/** Session-bound entry, resume, observation and exit. Raw locations stay in memory. */
class VisitCoordinator(private val api: StreetCalling, private val store: IntentStore, private val clock: ServerClock) {
    var state: String = "not_joined"; private set
    var visit: JSONObject? = null; private set
    var area: StreetArea? = null; private set
    var ghost = false; private set
    private var modeVersion = 0
    private var planner: ObservationPlanner? = null

    @Synchronized fun enter(stickerId: String? = null, review: Boolean = false) {
        if (store.read().has("exit")) finishExit()
        val saved = store.read()
        if (saved.has("attempt")) {
            val id = saved.getString("attempt")
            val result = api.call("checkin_result", JSONObject().put("attempt_id", id))
            when (result.getString("state")) {
                "succeeded" -> { store.update { it.remove("attempt") }; resume(); return }
                "pending" -> { clock.synchronize(api); commit(id); return }
                else -> store.update { it.remove("attempt") }
            }
        }
        state = "offline"
        clock.synchronize(api)
        val prepared = api.call(if (review) "checkin_prepare_review" else "checkin_prepare",
            if (review) JSONObject() else JSONObject().put("sticker_id", stickerId ?: throw ClientFailure("invalid_input")))
        val id = prepared.getString("attempt_id")
        store.update { it.put("attempt", id) }
        commit(id)
    }
    private fun commit(id: String) {
        api.call("checkin_commit", JSONObject().put("attempt_id", id))
        store.update { it.remove("attempt") }
        resume()
    }
    @Synchronized fun resume() {
        if (store.read().has("exit")) finishExit()
        if (store.read().has("attempt")) {
            val id = store.read().getString("attempt")
            val result = api.call("checkin_result", JSONObject().put("attempt_id", id))
            if (result.getString("state") != "pending") store.update { it.remove("attempt") }
        }
        val response = api.call("visit_get")
        modeVersion = response.optInt("mode_version")
        ghost = response.optBoolean("ghost_preference")
        val active = response.optJSONObject("visit")?.takeIf { it.optString("state") == "active" }
        visit = active
        if (active == null) { planner = null; area = null; state = "not_joined"; return }
        if (!active.optBoolean("is_writer")) { planner = null; state = "other_device"; return }
        val street = api.call("street_get")
        val boundary = street.optJSONArray("area") ?: throw ClientFailure("invalid_response")
        val vertices = (0 until boundary.length()).map { index ->
            val coordinate = boundary.getJSONObject(index)
            GeoCoordinate(coordinate.getDouble("lat"), coordinate.getDouble("lon"))
        }
        area = StreetArea(street.getInt("area_version"), vertices)
        clock.synchronize(api)
        store.update { record ->
            val id = active.getString("id")
            if (record.optString("visit") != id) record.put("last_observation_number", active.optInt("last_seq"))
            else record.put("last_observation_number", maxOf(record.optInt("last_observation_number"), active.optInt("last_seq")))
            record.put("visit", id).put("mode_version", modeVersion).put("ghost", ghost)
        }
        planner = ObservationPlanner(area!!, Instant.parse(active.getString("entered_at")),
            Instant.parse(active.getString("expires_at")), ghost)
        state = if (ghost) "ghost" else "observing"
    }
    @Synchronized fun observe(sample: LocationSample, deviceWall: Instant = Instant.now()) {
        val current = visit ?: return
        val plan = planner ?: return
        if (clock.needsSynchronization()) clock.synchronize(api)
        val now = clock.now()
        if (plan.expired(now)) { state = "expired"; planner = null; return }
        if (plan.noLocation(now)) state = "no_location"
        val observation = plan.receive(sample, now, deviceWall) ?: return
        val id = UUID.fromString(current.getString("id"))
        val nextSequence = store.nextObservation(id)
        if (observation.verdict == "outside") {
            store.update { it.put("exit", JSONObject().put("visit_id", id.toString()).put("reason", "outside")) }
            state = "exit_pending"; planner = null
        }
        val payload = JSONObject().put("visit_id", id.toString()).put("seq", nextSequence)
            .put("area_version", area!!.version).put("observed_at", observation.measuredAt.toString())
            .put("accuracy_m", observation.accuracy).put("verdict", observation.verdict).put("mode_version", modeVersion)
        observation.point?.let { payload.put("point", JSONObject().put("x", it.x).put("y", it.y)) }
        try {
            val result = api.call("visit_observe", payload)
            if (result.optString("result") == "ended") { store.update { it.remove("exit"); it.remove("visit") }; state = "ended"; planner = null; visit = null }
            else if (result.optString("result") == "accepted") { plan.accepted(observation, now); state = if (ghost) "ghost" else "observing" }
        } catch (failure: ClientFailure) {
            state = if (observation.verdict == "outside") "exit_pending" else "offline"
            throw failure
        }
    }
    @Synchronized fun exit(reason: String = "manual") {
        require(reason in setOf("manual", "logout", "outside"))
        planner = null; state = "exiting"
        val id = visit?.optString("id")?.takeIf(String::isNotBlank) ?: store.read().optString("visit").takeIf(String::isNotBlank)
        store.update { record ->
            if (id != null) record.put("exit", JSONObject().put("visit_id", id).put("reason", reason))
        }
        try { finishExit() } catch (failure: Exception) { state = "exit_pending"; throw failure }
    }
    private fun finishExit() {
        val record = store.read()
        record.optString("attempt").takeIf(String::isNotBlank)?.let { id ->
            try { api.call("checkin_cancel", JSONObject().put("attempt_id", id)) }
            catch (failure: ApiFailure) { if (failure.word != "not_found") throw failure }
        }
        record.optJSONObject("exit")?.let { pending ->
            try { api.call("visit_end", pending) }
            catch (failure: ApiFailure) { if (failure.word !in setOf("wrong_writer", "not_found", "inactive_visit")) throw failure }
        }
        store.update { it.remove("attempt"); it.remove("visit"); it.remove("exit"); it.remove("last_observation_number") }
        visit = null; area = null; planner = null; state = "not_joined"
    }
}
