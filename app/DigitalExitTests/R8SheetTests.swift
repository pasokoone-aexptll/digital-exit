import Testing
@testable import DigitalExit

@MainActor struct R8SheetTests {
    @Test func cancelIsOnlyAvailableForPlannedAttendance() {
        let fixture = PinFixture()
        for state in ["none", "planned", "arrived", "host"] {
            fixture.model.selected = fixture.pin(state: state)
            #expect(fixture.model.canCancelAttendance == (state == "planned"))
        }
        fixture.model.selected = fixture.pin(state: "planned")
        fixture.model.working = true
        #expect(!fixture.model.canCancelAttendance)
    }
    @Test func editorNoticeRoutesToMapAndCanBeDismissed() async {
        let fixture = PinFixture()
        await fixture.editing()
        fixture.error = APIError("active_limit")
        await fixture.model.save()
        #expect(fixture.model.surface == .edit)
        #expect(fixture.model.mapNotice?.key == "txt.err.active_limit")
        let draft = fixture.model.draft
        fixture.model.dismissMapNotice()
        #expect(fixture.model.mapNotice == nil)
        #expect(fixture.model.draft == draft)
    }
    @Test func placementNoticeDismissesAndReturnsOnlyAfterMoving() async {
        let fixture = PinFixture()
        await fixture.editing()
        fixture.model.beginPlace(current: fixture.center)
        let outside = GeoCoordinate(latitude: fixture.center.latitude - 1, longitude: fixture.center.longitude)
        fixture.model.candidate = outside
        #expect(fixture.model.mapNotice?.key == "txt.pin.place_outside")
        fixture.model.dismissMapNotice()
        #expect(fixture.model.mapNotice == nil)
        fixture.model.candidate = fixture.center
        #expect(fixture.model.mapNotice == nil)
        fixture.model.candidate = outside
        #expect(fixture.model.mapNotice?.key == "txt.pin.place_outside")
        fixture.model.backFromPlace()
        #expect(fixture.model.mapNotice == nil)
    }
    @Test func detailNoticeStaysInDetail() {
        let fixture = PinFixture()
        fixture.model.surface = .detail
        fixture.model.notice = Copy("txt.pin.gone")
        #expect(fixture.model.mapNotice == nil)
    }
    @Test func placementBackPreservesDraftAndHidesMapNotice() async {
        let fixture = PinFixture()
        await fixture.editing()
        let draft = fixture.model.draft
        fixture.model.beginPlace(current: fixture.center)
        fixture.model.candidate = fixture.center
        fixture.model.backFromPlace()
        #expect(fixture.model.draft == draft)
        #expect(fixture.model.mapNotice == nil)
        #expect(fixture.model.candidate == nil)
    }
}
