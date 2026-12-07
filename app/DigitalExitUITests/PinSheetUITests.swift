import XCTest

// D0の起動確認。操作の受け入れテストは担当組が追加する。
final class PinSheetUITests: XCTestCase {
    @MainActor func testSampleOpens() {
        continueAfterFailure = false
        let app = SampleApp.launch(.pin, "pin_edit")
        XCTAssertTrue(app.descendants(matching: .any)["pin_edit.act.body"].firstMatch.waitForExistence(timeout: 15))
    }
}
