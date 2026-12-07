import XCTest

// D0の起動確認。操作の受け入れテストは担当組が追加する。
final class ChatGestureUITests: XCTestCase {
    @MainActor func testSampleOpens() {
        continueAfterFailure = false
        let app = SampleApp.launch(.chat, "map")
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 15))
    }
}
