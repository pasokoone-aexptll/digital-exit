package sh.dreamcloud.exit

import org.junit.Assert.*
import org.junit.Test
import sh.dreamcloud.exit.core.*

class LocationGeometryTest {
    @Test fun projectionOriginAndDirections() {
        val origin = StreetProjection.project(GeoCoordinate(LocationRules.originLatitude, LocationRules.centralLongitude))
        assertEquals(0.0, origin.x, 0.001)
        assertEquals(0.0, origin.y, 0.001)
        val north = StreetProjection.project(GeoCoordinate(36.00901233, LocationRules.centralLongitude))
        val east = StreetProjection.project(GeoCoordinate(LocationRules.originLatitude, 139.8444241))
        assertTrue(north.y in 999.8..1000.2)
        assertTrue(east.x in 999.8..1000.2)
    }

    @Test fun signedDistanceAndAccuracyTable() {
        val polygon = listOf(PlanePoint(0.0, 0.0), PlanePoint(100.0, 0.0), PlanePoint(100.0, 100.0), PlanePoint(0.0, 100.0))
        val cases = listOf(
            Triple(PlanePoint(50.0, 50.0), 10.0, LocationVerdict.INSIDE),
            Triple(PlanePoint(95.0, 50.0), 10.0, LocationVerdict.UNCERTAIN),
            Triple(PlanePoint(110.0, 50.0), 10.0, LocationVerdict.UNCERTAIN),
            Triple(PlanePoint(120.0, 50.0), 10.0, LocationVerdict.OUTSIDE),
        )
        for ((point, accuracy, expected) in cases) assertEquals(expected, StreetArea.verdict(StreetArea.signedDistance(point, polygon), accuracy))
    }

    @Test fun outsideNeedsSecondCandidateAndResets() {
        val outside = OutsideConfirmation()
        assertFalse(outside.accept(LocationVerdict.OUTSIDE, 0))
        assertFalse(outside.accept(LocationVerdict.OUTSIDE, 29000))
        assertTrue(outside.accept(LocationVerdict.OUTSIDE, 30000))
        assertFalse(outside.accept(LocationVerdict.INSIDE, 31000))
        assertFalse(outside.accept(LocationVerdict.OUTSIDE, 32000))
        assertFalse(outside.accept(LocationVerdict.OUTSIDE, 153000))
        assertTrue(outside.accept(LocationVerdict.OUTSIDE, 183000))
    }

    @Test fun pointUsesUnroundedMovementAndGridCenter() {
        val first = PresencePoint.choose(null, PlanePoint(-1.0, 1.0), 30.0)
        assertEquals(PlanePoint(-5.0, 5.0), first)
        assertEquals(first, PresencePoint.choose(first, PlanePoint(14.0, 5.0), 10.0))
        assertEquals(PlanePoint(15.0, 5.0), PresencePoint.choose(first, PlanePoint(16.0, 5.0), 10.0))
        assertEquals(first, PresencePoint.choose(first, PlanePoint(100.0, 100.0), 31.0))
    }
}
