package sh.dreamcloud.exit

import org.junit.Assert.*
import org.junit.Test
import sh.dreamcloud.exit.core.*
import java.time.Instant

class ObservationPlannerTest {
    private val start = Instant.parse("2026-12-13T00:00:00Z")
    private val center = GeoCoordinate(36.0, 139.8333333)
    private val area = StreetArea(1, listOf(GeoCoordinate(35.999, 139.832), GeoCoordinate(35.999, 139.835), GeoCoordinate(36.001, 139.835), GeoCoordinate(36.001, 139.832)))
    @Test fun rejectsStaleAndInvalidSamples() {
        val plan = ObservationPlanner(area, start, start.plusSeconds(10800), false)
        assertNull(plan.receive(LocationSample(GeoCoordinate(Double.NaN, center.longitude), start, 1.0), start, start))
        assertNull(plan.receive(LocationSample(center, start, -1.0), start, start))
        assertNull(plan.receive(LocationSample(center, start.minusSeconds(121), 1.0), start, start))
    }
    @Test fun pointCadenceAndHeartbeat() {
        val plan = ObservationPlanner(area, start, start.plusSeconds(10800), false)
        val first = plan.receive(LocationSample(center, start, 1.0), start, start)!!
        assertNotNull(first.point)
        plan.accepted(first, start)
        assertNull(plan.receive(LocationSample(center, start.plusSeconds(10), 1.0), start.plusSeconds(10), start.plusSeconds(10)))
        assertNull(plan.due(start.plusSeconds(179)))
        val heartbeat = plan.due(start.plusSeconds(180))!!
        assertNull(heartbeat.point)
        val moved = GeoCoordinate(36.0003, center.longitude)
        assertNotNull(plan.receive(LocationSample(moved, start.plusSeconds(181), 1.0), start.plusSeconds(181), start.plusSeconds(181))?.point)
    }
    @Test fun ghostNeverEmitsPoint() {
        val plan = ObservationPlanner(area, start, start.plusSeconds(10800), true)
        assertNull(plan.receive(LocationSample(center, start, 1.0), start, start)?.point)
    }
    @Test fun chronologicalSamplesAndMovementInterval() {
        val plan = ObservationPlanner(area,start,start.plusSeconds(10800),false)
        fun sample(measured:Long,now:Long,lat:Double=36.0) = plan.receive(
            LocationSample(GeoCoordinate(lat,center.longitude),start.plusSeconds(measured),1.0),
            start.plusSeconds(now),start.plusSeconds(now))
        assertNull(sample(-1,0))
        assertNull(sample(1,122))
        val first = sample(123,123)!!
        plan.accepted(first,start.plusSeconds(123))
        assertNull(sample(122,153,36.0005))
        assertNull(sample(152,152,36.0005))
        assertNotNull(sample(153,153,36.0005)?.point)
    }
}
