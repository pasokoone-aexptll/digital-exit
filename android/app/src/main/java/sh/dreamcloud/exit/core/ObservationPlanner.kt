package sh.dreamcloud.exit.core

import java.time.Instant

data class LocationSample(val coordinate: GeoCoordinate, val measuredAt: Instant, val accuracy: Double)
data class Observation(val verdict: String, val measuredAt: Instant, val accuracy: Double, val point: PlanePoint?)

/** Pure decision layer. Network and location callbacks are injected by the visit coordinator. */
class ObservationPlanner(private var area: StreetArea, private val startedAt: Instant, private val expiresAt: Instant, var ghost: Boolean) {
    private var lastMeasurement: Instant? = null
    private var lastUsable: Instant? = null
    private var acceptedAt: Instant? = null
    private val outside = OutsideConfirmation()
    var currentPoint: PlanePoint? = null; private set
    private var pendingPoint: PlanePoint? = null
    private var pendingMeasurement: Instant? = null
    private var pendingAccuracy = 0.0

    fun updateArea(next: StreetArea) {
        if (next.version != area.version) outside.accept(LocationVerdict.INSIDE, 0)
        area = next
    }
    fun noLocation(now: Instant) = now.epochSecond - (lastUsable ?: startedAt).epochSecond >= LocationRules.noLocationSeconds
    fun expired(now: Instant) = !now.isBefore(expiresAt)
    fun receive(sample: LocationSample, now: Instant, deviceWall: Instant): Observation? {
        if (!sample.coordinate.valid || !sample.accuracy.isFinite() || sample.accuracy < 0) return null
        val measured = now.plusMillis(sample.measuredAt.toEpochMilli() - deviceWall.toEpochMilli())
        if (now.epochSecond - measured.epochSecond > LocationRules.maximumAgeSeconds || measured.isBefore(startedAt) ||
            (lastMeasurement != null && measured.isBefore(lastMeasurement)) || expired(now)) return null
        lastMeasurement = measured; lastUsable = now
        val point = StreetProjection.project(sample.coordinate)
        val verdict = StreetArea.verdict(StreetArea.signedDistance(point, area.polygon), sample.accuracy)
        if (outside.accept(verdict, measured.toEpochMilli())) return Observation("outside", measured, sample.accuracy, null)
        if (verdict != LocationVerdict.INSIDE) return null
        if (!ghost) {
            val chosen = PresencePoint.choose(currentPoint, point, sample.accuracy)
            if (chosen != currentPoint) {
                currentPoint = chosen; pendingPoint = chosen; pendingMeasurement = measured; pendingAccuracy = sample.accuracy
            }
        }
        return due(now, measured, sample.accuracy)
    }
    fun due(now: Instant, measured: Instant = now, accuracy: Double = 0.0): Observation? {
        if (expired(now)) return null
        val elapsed = acceptedAt?.let { now.epochSecond - it.epochSecond }
        if (!ghost && pendingPoint != null && (elapsed == null || elapsed >= LocationRules.pointIntervalSeconds))
            return Observation("inside", pendingMeasurement ?: measured, pendingAccuracy, pendingPoint)
        if (elapsed == null || elapsed >= LocationRules.heartbeatIntervalSeconds)
            return Observation("inside", measured, accuracy, null)
        return null
    }
    fun accepted(observation: Observation, now: Instant) {
        acceptedAt = now
        if (observation.point == pendingPoint) { pendingPoint = null; pendingMeasurement = null }
    }
}
