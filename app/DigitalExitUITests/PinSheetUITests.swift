import XCTest

final class PinSheetUITests: XCTestCase {
    @MainActor private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }
    @MainActor private func state(_ app: XCUIApplication) throws -> [String: Double] {
        try SampleApp.gestureTrace(in: app).reduce(into: [:]) { result, frame in
            result.merge(frame, uniquingKeysWith: { _, new in new })
        }
    }
    @MainActor private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "C__" + name; attachment.lifetime = .keepAlways; add(attachment)
    }
    @MainActor func testSampleOpens() {
        continueAfterFailure = false
        let app = SampleApp.launch(.pin, "pin_edit")
        XCTAssertTrue(element(app, "pin_edit.act.body").waitForExistence(timeout: 15))
    }
    @MainActor func testCounterButtonsSwitchAndOutsideTap() throws {
        continueAfterFailure = false
        let app = SampleApp.launch(.pin, "pin_edit-capacity-expanded")
        let plus = element(app, "pin_edit.act.capacity_plus")
        XCTAssertTrue(plus.waitForExistence(timeout: 15))
        plus.tap()
        XCTAssertTrue(plus.exists)
        XCTAssertEqual(try state(app)["capacity"], 5)
        shot("capacity-plus")
        element(app, "pin_edit.act.capacity_minus").tap()
        XCTAssertTrue(plus.exists)
        XCTAssertEqual(try state(app)["capacity"], 4)
        element(app, "pin_edit.act.duration_expand").tap()
        XCTAssertFalse(plus.exists)
        XCTAssertTrue(element(app, "pin_edit.act.duration_plus").exists)
        XCTAssertEqual(try state(app)["counter"], 2)
        element(app, "pin_edit.act.duration_minus").tap()
        XCTAssertTrue(element(app, "pin_edit.act.duration_plus").exists)
        XCTAssertEqual(try state(app)["duration"], 5)
        shot("duration-minus")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.2)).tap()
        XCTAssertEqual(try state(app)["counter"], 0)
        XCTAssertFalse(element(app, "pin_edit.act.duration_plus").exists)
        XCTAssertTrue(element(app, "pin_edit.act.body").exists)
        shot("counter-outside")
    }
    @MainActor func testEmptyBodyDoesNotSubmit() throws {
        continueAfterFailure = false
        let app = SampleApp.launch(.pin, "pin_edit-ui")
        let save = element(app, "pin_edit.act.save")
        XCTAssertTrue(save.waitForExistence(timeout: 15))
        save.tap()
        XCTAssertEqual(try state(app)["writes"], 0)
        XCTAssertTrue(app.staticTexts["ステータスメッセージの入力が必要です"].exists)
        XCTAssertTrue(element(app, "pin_edit.act.body").exists)
        shot("empty-body-toast")
    }
    @MainActor func testSavingIsCenteredAndDisablesEditing() {
        continueAfterFailure = false
        let app = SampleApp.launch(.pin, "pin_edit-saving")
        let spinner = element(app, "pin_edit.st.saving")
        XCTAssertTrue(spinner.waitForExistence(timeout: 15))
        XCTAssertFalse(element(app, "pin_edit.act.save").isEnabled)
        XCTAssertFalse(element(app, "pin_edit.act.close").isEnabled)
        XCTAssertFalse(element(app, "pin_edit.act.body").isEnabled)
        let content = element(app, "pin_edit")
        XCTAssertEqual(spinner.frame.midX, content.frame.midX, accuracy: 4)
        XCTAssertEqual(spinner.frame.midY, content.frame.midY, accuracy: 4)
        shot("saving")
    }
    @MainActor func testKeyboardKeepsMapVisible() throws {
        continueAfterFailure = false
        let app = SampleApp.launch(.pin, "pin_edit")
        let body = element(app, "pin_edit.act.body")
        XCTAssertTrue(body.waitForExistence(timeout: 15))
        body.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(try state(app)["level"], 0.5)
        XCTAssertGreaterThan(body.frame.minY, app.frame.height * 0.25)
        let values = try state(app)
        let keyboardTop = try XCTUnwrap(values["keyboardTop"])
        let bodyHeight = try XCTUnwrap(values["bodyHeight"])
        // TextFieldのAX frameは文字の範囲。既存の入力欄の上下paddingを含めて測る。
        let fieldBottom = body.frame.maxY + (bodyHeight - body.frame.height) / 2
        let gap = keyboardTop - fieldBottom
        XCTAssertGreaterThanOrEqual(gap, -2)
        if #available(iOS 26.0, *) {
            XCTAssertLessThanOrEqual(gap.rounded(), 12)
        } else {
            // 半透明の sheet はキーボードとの間に、入力欄の高さ以内の余白が残る。
            XCTAssertLessThanOrEqual(gap, bodyHeight)
        }
        shot("editor-keyboard")
    }

    @MainActor func testThreeSheetHeightsByDraggingGrabber() throws {
        continueAfterFailure = false
        let app = SampleApp.launch(.pin, "pin_edit")
        let grabber = app.buttons["シートグラバー"]
        XCTAssertTrue(grabber.waitForExistence(timeout: 15))
        XCTAssertEqual(try state(app)["level"], 0.5)
        for (movement, level) in [(-0.25, 0.75), (-0.25, 1.0), (0.25, 0.75)] {
            let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: app.frame.height * movement)), withVelocity: .slow, thenHoldForDuration: 0.3)
            XCTAssertEqual(try state(app)["level"], level)
            shot("height-" + String(level))
        }
    }
    @MainActor func testHomeGlassPlusCallsCreate() throws {
        continueAfterFailure = false
        let app = SampleApp.launch(.pin, "home-ui")
        let plus = element(app, "home.act.create_pin")
        XCTAssertTrue(plus.waitForExistence(timeout: 15))
        XCTAssertGreaterThanOrEqual(plus.frame.width, 44)
        plus.tap()
        XCTAssertEqual(try state(app)["creates"], 1)
        shot("home-plus")
    }

    @MainActor func testEditTransitionKeepsLogoSizeAndBottomAlignment() throws {
        continueAfterFailure = false
        let app = SampleApp.launch(.pin, "pin-ui")
        let edit = app.buttons["編集"]
        XCTAssertTrue(edit.waitForExistence(timeout: 15))
        // 地図の上の段にも同じロゴがあるので、sheet の中（いちばん下）のロゴを使う。
        let oldLogo = sheetLogo(app).frame
        edit.tap()
        XCTAssertTrue(element(app, "pin_edit.act.body").waitForExistence(timeout: 10))
        let logo = sheetLogo(app)
        let title = app.staticTexts["PINを編集"]
        XCTAssertEqual(logo.frame.width, oldLogo.width, accuracy: 2)
        XCTAssertEqual(logo.frame.height, oldLogo.height, accuracy: 2)
        // ロゴの下端は文字の並びの線（ベースライン）。文字の枠の下端との差は、文字の下の余白（数pt）だけ。
        XCTAssertLessThanOrEqual(logo.frame.maxY, title.frame.maxY + 1)
        XCTAssertLessThan(title.frame.maxY - logo.frame.maxY, 7)
        XCTAssertEqual(try state(app)["surface"], 2)
        // 編集の × で、PIN の sheet に戻る。
        element(app, "pin_edit.act.close").tap()
        XCTAssertTrue(app.buttons["編集"].waitForExistence(timeout: 10))
        XCTAssertEqual(try state(app)["surface"], 1)
        shot("detail-to-edit")
    }

    @MainActor func testRosterOpensAtHalfAndScrollsToPlannedPeople() throws {
        continueAfterFailure = false
        let app = SampleApp.launch(.pin, "pin")
        let first = element(app, "pin.arrived.first")
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        XCTAssertEqual(try state(app)["level"], 0.5)
        let planned = element(app, "pin.planned.first")
        XCTAssertFalse(planned.isHittable)
        shot("rosters-initial")
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.84))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.55))
        for _ in 0..<3 where !planned.isHittable {
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTAssertTrue(element(app, "pin.planned.heading").isHittable)
        XCTAssertTrue(planned.isHittable)
        shot("rosters-planned")
    }
    @MainActor func testNoPlannedPeopleHidesHeading() {
        continueAfterFailure = false
        let app = SampleApp.launch(.pin, "pin-no-planned")
        XCTAssertTrue(element(app, "pin.arrived.first").waitForExistence(timeout: 15))
        XCTAssertFalse(element(app, "pin.planned.heading").exists)
        XCTAssertFalse(element(app, "pin.planned_list").exists)
        shot("no-planned-people")
    }

    private func sheetLogo(_ app: XCUIApplication) -> XCUIElement {
        app.images.matching(identifier: "map-logo").allElementsBoundByIndex.max { $0.frame.minY < $1.frame.minY } ?? app.images["map-logo"]
    }
}
