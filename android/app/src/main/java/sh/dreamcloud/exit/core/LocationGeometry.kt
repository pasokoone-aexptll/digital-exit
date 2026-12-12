package sh.dreamcloud.exit.core

import kotlin.math.*

object LocationRules {
    const val maximumAgeSeconds = 120L
    const val outsideConfirmationSeconds = 30L
    const val outsideResetSeconds = 120L
    const val pointAccuracyMeters = 30.0
    const val movementMeters = 20.0
    const val gridMeters = 10.0
    const val pointIntervalSeconds = 30L
    const val heartbeatIntervalSeconds = 180L
    const val noLocationSeconds = 60L
    const val visitDurationSeconds = 3 * 60 * 60L
    const val centralLongitude = 139.8333333
    const val originLatitude = 36.0
    const val scale = 0.9999
}

data class GeoCoordinate(val latitude: Double, val longitude: Double) {
    val valid get() = latitude.isFinite() && longitude.isFinite() && latitude in -90.0..90.0 && longitude in -180.0..180.0
}
data class PlanePoint(val x: Double, val y: Double) {
    fun distance(other: PlanePoint) = hypot(x - other.x, y - other.y)
    fun gridCenter() = PlanePoint(floor(x / LocationRules.gridMeters) * LocationRules.gridMeters + LocationRules.gridMeters / 2,
        floor(y / LocationRules.gridMeters) * LocationRules.gridMeters + LocationRules.gridMeters / 2)
}

object StreetProjection {
    fun project(coordinate: GeoCoordinate): PlanePoint {
        val a = 6378137.0
        val f = 1 / 298.257223563
        val n = f / (2 - f)
        val e = sqrt(f * (2 - f))
        val n2 = n*n; val n3 = n2*n; val n4 = n3*n; val n5 = n4*n; val n6 = n5*n
        val radius = a / (1+n) * (1+n2/4+n4/64+n6/256)
        val alpha = doubleArrayOf(
            n/2 - 2*n2/3 + 5*n3/16 + 41*n4/180 - 127*n5/288 + 7891*n6/37800,
            13*n2/48 - 3*n3/5 + 557*n4/1440 + 281*n5/630 - 1983433*n6/1935360,
            61*n3/240 - 103*n4/140 + 15061*n5/26880 + 167603*n6/181440,
            49561*n4/161280 - 179*n5/168 + 6601661*n6/7257600,
            34729*n5/80640 - 3418889*n6/1995840,
            212378941*n6/319334400)
        fun conformal(latitude: Double, delta: Double): PlanePoint {
            val phi = Math.toRadians(latitude); val lambda = Math.toRadians(delta)
            val tau = tan(phi)
            val sigma = sinh(e * atanh(e * tau / hypot(1.0, tau)))
            val t = tau * hypot(1.0, sigma) - sigma * hypot(1.0, tau)
            val xi = atan2(t, cos(lambda)); val eta = asinh(sin(lambda) / hypot(t, cos(lambda)))
            var north = xi; var east = eta
            for ((index, coefficient) in alpha.withIndex()) {
                val j = 2.0 * (index + 1)
                north += coefficient * sin(j * xi) * cosh(j * eta)
                east += coefficient * cos(j * xi) * sinh(j * eta)
            }
            return PlanePoint(east, north)
        }
        val point = conformal(coordinate.latitude, coordinate.longitude - LocationRules.centralLongitude)
        val origin = conformal(LocationRules.originLatitude, 0.0)
        return PlanePoint(LocationRules.scale * radius * point.x, LocationRules.scale * radius * (point.y - origin.y))
    }
}

enum class LocationVerdict { INSIDE, OUTSIDE, UNCERTAIN }
class StreetArea(val version: Int, vertices: List<GeoCoordinate>) {
    val vertices = vertices.toList()
    val polygon = this.vertices.map(StreetProjection::project)
    init { if (vertices.size < 3 || vertices.any { !it.valid } || polygon.any { !it.x.isFinite() || !it.y.isFinite() }) throw ClientFailure("invalid_response") }
    fun reviewCoordinate() = GeoCoordinate(vertices.map { it.latitude }.average(), vertices.map { it.longitude }.average())
    companion object {
        fun signedDistance(point: PlanePoint, polygon: List<PlanePoint>): Double {
            var inside = false; var nearest = Double.POSITIVE_INFINITY
            for (index in polygon.indices) {
                val a = polygon[index]; val b = polygon[(index + 1) % polygon.size]
                val dx = b.x - a.x; val dy = b.y - a.y; val length = dx*dx + dy*dy
                val t = if (length == 0.0) 0.0 else (((point.x-a.x)*dx + (point.y-a.y)*dy)/length).coerceIn(0.0, 1.0)
                nearest = min(nearest, point.distance(PlanePoint(a.x+t*dx, a.y+t*dy)))
                if ((a.y > point.y) != (b.y > point.y) && point.x < (b.x-a.x)*(point.y-a.y)/(b.y-a.y)+a.x) inside = !inside
            }
            return if (inside) nearest else -nearest
        }
        fun verdict(distance: Double, accuracy: Double) = when {
            distance > accuracy -> LocationVerdict.INSIDE
            distance < -accuracy -> LocationVerdict.OUTSIDE
            else -> LocationVerdict.UNCERTAIN
        }
    }
}

class OutsideConfirmation {
    var firstMillis: Long? = null; private set
    fun accept(verdict: LocationVerdict, timeMillis: Long): Boolean {
        if (verdict == LocationVerdict.INSIDE) firstMillis = null
        if (verdict != LocationVerdict.OUTSIDE) return false
        val first = firstMillis
        if (first == null || timeMillis - first > LocationRules.outsideResetSeconds * 1000) { firstMillis = timeMillis; return false }
        return timeMillis - first >= LocationRules.outsideConfirmationSeconds * 1000
    }
}

object PresencePoint {
    fun choose(current: PlanePoint?, position: PlanePoint, accuracy: Double): PlanePoint? {
        if (accuracy > LocationRules.pointAccuracyMeters || (current != null && position.distance(current) <= LocationRules.movementMeters)) return current
        return position.gridCenter()
    }
}
