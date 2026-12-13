import XCTest
import UIKit

final class CommonComponentsUITests: XCTestCase {
    @MainActor func testResendGaugeRestartsAfterWait() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--p29-sample", "auth_code", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        let resend = app.buttons["メッセージを再送信"]
        XCTAssertTrue(resend.waitForExistence(timeout: 80))
        resend.tap()
        let waiting = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "秒後に再送信")).firstMatch
        XCTAssertTrue(waiting.waitForExistence(timeout: 10))
    }

    @MainActor private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    @MainActor func testGhostMenuSelectionAndDismissal() {
        let app = SampleApp.launch(.components, "public")
        let toggle = app.buttons["cmp.ghost_toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        toggle.tap()
        XCTAssertTrue(app.buttons["ゴーストモード"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "ゴースト中も人数")).firstMatch.exists)
        shot(app, "public-opened")
        app.buttons["ゴーストモード"].tap()
        XCTAssertEqual(toggle.label, "ゴーストモード")
        toggle.tap(); shot(app, "ghost-opened")
        app.buttons["通常モード"].tap()
        XCTAssertEqual(toggle.label, "通常モード")
        toggle.tap()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.2)).tap()
        XCTAssertTrue(toggle.exists)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "ゴーストモード")).count, 0)
    }

    @MainActor func testToastClosesByTouch() {
        let app = SampleApp.launch(.components, "toast")
        XCTAssertTrue(app.otherElements["cmp.toast"].waitForExistence(timeout: 10))
        shot(app, "toast")
        app.buttons["閉じる"].tap()
        XCTAssertTrue(app.otherElements["cmp.toast"].waitForNonExistence(timeout: 5))
    }

    @MainActor func testToastRetryDoesNotClose() {
        let app = SampleApp.launch(.components, "toast-retry")
        let retry = app.buttons["cmp.toast.act.retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        retry.tap()
        XCTAssertTrue(retry.exists)
        XCTAssertEqual(app.otherElements["cmp.toast"].value as? String, "1")
        shot(app, "toast-retry")
    }

    @MainActor func testAllTabsSelectByTouchAndKeepBadge() {
        let app = SampleApp.launch(.components, "tab-inbox-badge")
        for tab in ["home", "map", "inbox", "settings"] {
            let button = app.buttons["tab." + tab]
            XCTAssertTrue(button.waitForExistence(timeout: 10))
            button.tap()
            XCTAssertTrue(button.isSelected)
            XCTAssertTrue(app.descendants(matching: .any)["cmp.tab_bar.inbox_badge"].firstMatch.exists)
            shot(app, "tab-touch-" + tab)
        }
    }

    @MainActor func testDefaultStreetIconUsesOwnerArtwork() throws {
        let app = SampleApp.launch(.components, "default-icon")
        let screenshot = app.screenshot()
        let source = try XCTUnwrap(screenshot.image.cgImage)
        let point = CGRect(x: source.width / 2, y: Int(Double(source.height) * 0.53), width: 1, height: 1)
        let pixel = try XCTUnwrap(source.cropping(to: point))
        var rgba = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(data: &rgba, width: 1, height: 1, bitsPerComponent: 8,
            bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        // 同じ位置に出るオーナー素材の灰色を確かめる。
        for (actual, expected) in zip(rgba.prefix(3), [0x74, 0x77, 0x81]) {
            XCTAssertLessThanOrEqual(abs(Int(actual) - expected), 2, "artwork pixel: \(rgba)")
        }
        shot(app, "default-icon")
    }

    @MainActor func testDraftBubbleUpdatesAndDisappearsWhenEmpty() {
        let app = SampleApp.launch(.components, "preview")
        let input = app.textFields["fixture.preview.body"]
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        shot(app, "preview-recruiting")
        input.tap()
        input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (input.value as? String ?? "").count))
        XCTAssertFalse(app.staticTexts["保存しました"].exists)
        shot(app, "preview-empty")
        input.typeText("updated")
        XCTAssertTrue(app.staticTexts["updated"].exists)
        app.switches["fixture.preview.recruiting"].tap()
        XCTAssertTrue(app.staticTexts["updated"].exists)
        shot(app, "preview-plain-updated")
    }

    @MainActor func testSheetBackgroundRemainsInteractiveAndExpands() {
        let app = SampleApp.launch(.components, "sheet")
        let open = app.buttons["fixture.sheet.open"]
        XCTAssertTrue(open.waitForExistence(timeout: 10)); open.tap()
        let close = app.buttons["fixture.sheet.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        let background = app.buttons["fixture.sheet.background"]
        background.tap()
        XCTAssertEqual(background.value as? String, "1")
        XCTAssertTrue(close.exists)
        shot(app, "sheet-medium")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.64)).press(forDuration: 0.1,
            thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.16)))
        XCTAssertTrue(close.exists)
        shot(app, "sheet-large")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
    }
}
