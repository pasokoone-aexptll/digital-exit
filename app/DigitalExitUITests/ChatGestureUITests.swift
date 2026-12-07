import XCTest

final class ChatGestureUITests: XCTestCase {
    @MainActor func testSampleOpens() {
        let app = SampleApp.launch(.chat, "map")
        XCTAssertTrue(app.textViews["map.chat.act.input"].waitForExistence(timeout: 15))
    }

    @MainActor func testProductionMapPanelScroll() throws {
        let app = launch("map-many")
        let initial = try XCTUnwrap(try history(app).last)
        dragHistory(app)
        waitForTrace(app) { frames in abs((frames.last { $0["height"] != nil }?["height"] ?? 0) - (initial["height"] ?? 0)) < 1 }
        let frames = try history(app)
        let dragging = frames.filter { $0["phase"] == 1 }
        XCTAssertGreaterThan(dragging.count, 5)
        let last = try XCTUnwrap(frames.last)
        XCTAssertLessThan(last["offset"] ?? 0, initial["offset"] ?? 0)
        XCTAssertEqual(last["offset"] ?? 0, dragging.last?["offset"] ?? 0, accuracy: 1)
        XCTAssertEqual(last["phase"], 0)
        save("map-after-real-drag")
    }

    @MainActor func testEmptyAndOneRowAreBottomAlignedAndWhitespacePansMap() throws {
        for sample in ["ui-empty", "ui-one"] {
            let app = launch(sample)
            save(sample)
            let composer = try XCTUnwrap(try trace(app).last { $0["composerY"] != nil })
            if sample == "ui-empty" {
                let empty = app.staticTexts["まだ会話はありません"]
                XCTAssertTrue(empty.exists)
                XCTAssertLessThan(try XCTUnwrap(composer["composerY"]) - empty.frame.maxY, 30)
                XCTAssertGreaterThan(try XCTUnwrap(composer["composerY"]) - empty.frame.maxY, 0)
            } else {
                let row = try XCTUnwrap(try history(app).last)
                XCTAssertLessThan(try XCTUnwrap(composer["composerY"]) - (row["rowBottom"] ?? 0), 30)
            }
            let old = try trace(app).last { $0["cameraLatitude"] != nil }
            // チャット枠内、投稿より上の空白。ここでMapKit自身へpanが届くことを確認する。
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.64))
            start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.61)))
            let next = try XCTUnwrap(try trace(app).last { $0["cameraLatitude"] != nil })
            XCTAssertNotEqual(old?["cameraLongitude"], next["cameraLongitude"])
            XCTAssertFalse(try history(app).contains { $0["phase"] == 1 })
            if sample == "ui-one" {
                let row = try XCTUnwrap(try history(app).last)
                let y = try XCTUnwrap(row["rowY"]) + 28
                let origin = app.coordinate(withNormalizedOffset: .zero)
                let right = app.frame.width - 28
                let camera = try trace(app).last { $0["cameraLongitude"] != nil }
                origin.withOffset(CGVector(dx: right, dy: y)).press(forDuration: 0.05,
                    thenDragTo: origin.withOffset(CGVector(dx: right - 45, dy: y)))
                XCTAssertNotEqual(try trace(app).last { $0["cameraLongitude"] != nil }?["cameraLongitude"], camera?["cameraLongitude"])
                XCTAssertFalse(try history(app).contains { $0["phase"] == 1 })
            }
        }
    }

    @MainActor func testFingerTracksRevealReleaseStopsAndLatestAnimates() throws {
        let app = launch("ui-many")
        save("ui-many")
        let initial = try XCTUnwrap(try history(app).last)
        dragHistory(app)
        waitForTrace(app) { frames in abs((frames.last { $0["height"] != nil }?["height"] ?? 0) - (initial["height"] ?? 0)) < 1 }
        let frames = try history(app)
        let dragging = frames.filter { $0["phase"] == 1 }
        XCTAssertGreaterThan(dragging.count, 5, "実際のpan中の記録が必要")
        let start = try XCTUnwrap(dragging.dropFirst(2).first)
        let held = try XCTUnwrap(dragging.last)
        XCTAssertGreaterThan((held["time"] ?? 0) - (start["time"] ?? 0), 0.4)
        XCTAssertGreaterThan(dragging.map { $0["height"] ?? 0 }.max() ?? 0, (initial["height"] ?? 0) + 100)
        for frame in dragging.dropFirst(2) {
            XCTAssertEqual(frame["viewport"] ?? 0, initial["viewport"] ?? 0, accuracy: 1)
            let rowMovement = (frame["rowY"] ?? 0) - (start["rowY"] ?? 0)
            let fingerMovement = (frame["fingerY"] ?? 0) - (start["fingerY"] ?? 0)
            XCTAssertEqual(rowMovement, fingerMovement, accuracy: 3, "展開しても指の下の行を飛ばさない")
        }
        let released = try XCTUnwrap(frames.last)
        XCTAssertEqual(released["phase"], 0)
        XCTAssertEqual(released["offset"] ?? 0, held["offset"] ?? 0, accuracy: 1)
        XCTAssertEqual(released["height"] ?? 0, initial["height"] ?? 0, accuracy: 1)
        XCTAssertLessThan(released["offset"] ?? 0, initial["offset"] ?? 0)
        save("ui-after-drag")
        let marker = (try history(app)).count
        app.buttons["最新へ"].tap()
        waitForTrace(app) { frames in abs((frames.last { $0["offset"] != nil }?["offset"] ?? 0) - (initial["offset"] ?? 0)) < 1 }
        let jump = Array(try history(app).dropFirst(marker)).filter { $0["phase"] == 2 }
        XCTAssertGreaterThan(jump.count, 2)
        for frame in jump { XCTAssertEqual(frame["height"] ?? 0, initial["height"] ?? 0, accuracy: 1) }
        XCTAssertGreaterThan(Set(jump.compactMap { $0["offset"].map { Int($0) } }).count, 2, "最新まで途中の位置を通って移動する")
        XCTAssertEqual(try XCTUnwrap(try history(app).last?["offset"]), initial["offset"] ?? 0, accuracy: 1)
    }

    @MainActor func testNewPostDoesNotMoveReleasedReadingPosition() throws {
        let app = launch("ui-many")
        dragHistory(app)
        let previous = try XCTUnwrap(try history(app).last)
        XCTAssertEqual(previous["history"], 1)
        app.buttons["sample.chat.incoming"].tap()
        let current = try XCTUnwrap(try history(app).last)
        XCTAssertEqual(current["count"], 61)
        XCTAssertEqual(current["rowY"] ?? 0, previous["rowY"] ?? 0, accuracy: 1)
        XCTAssertEqual(current["offset"] ?? 0, previous["offset"] ?? 0, accuracy: 1)
        XCTAssertTrue(app.buttons["最新へ"].exists)
        save("ui-incoming-while-reading")
    }

    @MainActor func testComposerMultilineShrinksAndOutsideTapDismisses() throws {
        let app = launch("ui-one")
        let field = app.textViews["map.chat.act.input"]
        let initial = try XCTUnwrap(try trace(app).last { $0["composerHeight"] != nil }?["composerHeight"])
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        field.typeText("sample\nsecond\nthird\nfourth")
        let multi = try XCTUnwrap(try trace(app).last { $0["composerHeight"] != nil })
        XCTAssertGreaterThan(multi["composerHeight"] ?? 0, initial + 40)
        XCTAssertEqual(multi["multiline"], 1)
        XCTAssertGreaterThan(app.buttons["送信"].frame.midY, field.frame.midY)
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        XCTAssertFalse(try history(app).contains { $0["phase"] == 1 })
        save("ui-input-multiple")
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 26))
        let compact = try XCTUnwrap(try trace(app).last { $0["composerHeight"] != nil })
        XCTAssertEqual(compact["composerHeight"] ?? 0, initial, accuracy: 1)
        XCTAssertEqual(compact["multiline"], 0)
        save("ui-input-deleted")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        save("ui-keyboard-dismissed")
    }

    // シュッと動かしたときは広げず、小さいまま慣性でスクロールする。
    @MainActor func testFlickScrollsWithInertiaWithoutExpanding() throws {
        let app = launch("ui-many")
        let initial = try XCTUnwrap(try history(app).last)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.72)).press(forDuration: 0.01,
            thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.88)),
            withVelocity: XCUIGestureVelocity(rawValue: 2500), thenHoldForDuration: 0)
        waitForTrace(app) { frames in frames.last { $0["phase"] != nil }?["phase"] == 0 && frames.contains { $0["phase"] == 3 } }
        let frames = Array(try history(app).drop { $0["phase"] != 1 })
        XCTAssertTrue(frames.contains { $0["flick"] == 1 }, "速い指の動きをシュッと見なす")
        XCTAssertTrue(frames.contains { $0["phase"] == 3 }, "指を離したあとも慣性で動く")
        for frame in frames { XCTAssertEqual(frame["height"] ?? 0, initial["height"] ?? 0, accuracy: 1, "シュッでは広げない") }
        let released = try XCTUnwrap(frames.last { $0["phase"] == 1 })
        let stopped = try XCTUnwrap(frames.last)
        XCTAssertLessThan(stopped["offset"] ?? 0, (released["offset"] ?? 0) - 20, "離した所より先まで進む")
        save("ui-after-flick")
    }

    @MainActor func testSendingHasNoToastAndFailureHasToast() {
        var app = launch("ui-sending")
        XCTAssertFalse(app.staticTexts["保存しています…"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["cmp.toast"].firstMatch.exists)
        XCTAssertFalse(app.buttons["送信"].isEnabled)
        save("ui-sending")
        app = launch("ui-failed")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "通信できません。")).firstMatch.exists)
        save("ui-failed")
    }

    @MainActor func testStationaryTouchDoesNotExpandAndRowMenuStillOpens() throws {
        let app = launch("ui-one")
        let last = try XCTUnwrap(try history(app).last)
        let rowY = try XCTUnwrap(last["rowY"])
        let origin = app.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: 160, dy: rowY + 28)).press(forDuration: 1.2)
        XCTAssertFalse(try history(app).contains { $0["phase"] == 1 })
        XCTAssertTrue(app.buttons["ブロック"].exists || app.buttons["通報"].exists)
        save("ui-long-press")
    }

    @MainActor private func waitForTrace(_ app: XCUIApplication, condition: @escaping ([[String: Double]]) -> Bool) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { condition((try? SampleApp.gestureTrace(in: app)) ?? []) }
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
    }
    @MainActor private func launch(_ sample: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = SampleApp.launch(.chat, sample)
        XCTAssertTrue(app.textViews["map.chat.act.input"].waitForExistence(timeout: 15))
        return app
    }
    @MainActor private func dragHistory(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.72)).press(forDuration: 0.05,
            thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.88)),
            withVelocity: XCUIGestureVelocity(rawValue: 180), thenHoldForDuration: 0.5)
    }
    @MainActor private func trace(_ app: XCUIApplication) throws -> [[String: Double]] { try SampleApp.gestureTrace(in: app) }
    @MainActor private func history(_ app: XCUIApplication) throws -> [[String: Double]] { try trace(app).filter { $0["offset"] != nil } }
    @MainActor private func save(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
}
