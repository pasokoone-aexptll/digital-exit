import XCTest

@MainActor enum SampleApp {
    enum Family: String {
        case components = "--p28-sample"
        case map = "--p30-sample"
        case chat = "--p31-sample"
        case pin = "--p32-sample"
        case settings = "--p34-sample"
        case onboarding = "--p29b-sample"
    }
    static let fixedNow = "2026-12-04T05:08:00Z"

    // 既存Debug Samplesは合成データのみ。認証・本番APIを使わない。
    static func launch(_ family: Family, _ sample: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", family.rawValue, sample,
                               "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launchEnvironment["DX_UI_TEST_NOW"] = fixedNow
        app.launchEnvironment["TZ"] = "Asia/Tokyo"
        app.launch()
        return app
    }

    // 各組がGestureTraceReadoutをDebug画面へ置いた場合の読み取り口。
    static func gestureTrace(in app: XCUIApplication) throws -> [[String: Double]] {
        let node = app.descendants(matching: .any)["ui-test.gesture-trace"].firstMatch
        let text = try XCTUnwrap(node.value as? String)
        return try JSONDecoder().decode([[String: Double]].self, from: Data(text.utf8))
    }
}
