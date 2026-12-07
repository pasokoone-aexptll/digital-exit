import XCTest

// D0の起動確認。操作の受け入れテストは担当組が追加する。
final class MapPlacementUITests: XCTestCase {
    @MainActor func testSampleOpens() {
        continueAfterFailure = false
        let app = SampleApp.launch(.map, "map")
        XCTAssertTrue(app.descendants(matching: .any)["map"].firstMatch.waitForExistence(timeout: 15))
    }
}
