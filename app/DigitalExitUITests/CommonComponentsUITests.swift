import XCTest

// D0の起動確認。操作の受け入れテストは担当組が追加する。
final class CommonComponentsUITests: XCTestCase {
    @MainActor func testSampleOpens() {
        continueAfterFailure = false
        let app = SampleApp.launch(.components, "toast")
        XCTAssertTrue(app.descendants(matching: .any)["cmp.toast"].firstMatch.waitForExistence(timeout: 15))
    }
}
