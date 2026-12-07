#if DEBUG
import SwiftUI
import MapKit

@MainActor struct ChatSamples: View {
    static var requested: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--p31-sample"), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }
    let sample: String
    @State private var model: ChatPresentation
    init(sample: String) {
        self.sample = sample
        _model = State(initialValue: Self.makeModel(sample: sample))
    }
    static func makeModel(sample: String = "map") -> ChatPresentation {
        let now = ISO8601DateFormatter().date(from: "2026-12-04T05:08:00Z")!
        let restricted = sample == "restricted" ? now.addingTimeInterval(ChatRules.lifetime) : nil
        let model = ChatPresentation(clock: ClockSource(monotonic: { 0 }, wall: { now }), restrictedUntil: { restricted },
                                     api: { _, _ in throw ClientFailure.offline }, submit: { _ in throw ClientFailure.offline })
        model.now = now; model.load = .ready(true)
        let format = ISO8601DateFormatter(); format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let date = JSONValue.string(format.string(from: now))
        let since = JSONValue.string(format.string(from: now.addingTimeInterval(-ChatRules.levelInterval)))
        let count = sample == "ui-empty" ? 0 : sample == "ui-one" ? 1 : (sample.hasPrefix("ui-") || sample == "map-many") ? 60 : sample == "expanded" ? 13 : 5
        for index in 0..<count {
            let arrival = sample == "arrival" || (sample != "post" && sample != "mine" && index % 5 == 2)
            let person: JSONValue = .object(["id": .string("sample-\(index)"), "name": .string("あおい"), "avatar_path": .string("sample-\(index % 5)")])
            let row: JSONValue = .object(["id": .string("row-\(index)"), "kind": .string(arrival ? "arrival" : "post"), "author": person,
                "mine": .bool(sample == "mine"), "body": arrival ? .null : .string("@あおい 公園のベンチにいます。"),
                "mentions": .array([.object(["person": person, "name_at_send": .string("あおい")])]), "created_at": date,
                "level_since": index % 5 == 0 ? since : .null])
            model.messages.append(ChatMessage(row)!)
        }
        model.historyDragging = sample == "expanded"; model.readingHistory = sample == "expanded"; model.keyboard = sample == "keyboard"
        model.newMessages = sample == "map"
        if sample == "empty" || sample == "ui-empty" { model.messages = []; model.load = .empty(Copy("txt.chat.empty")) }
        if sample == "sending" || sample == "ui-sending" { model.sending = true }
        if sample == "send_failed" || sample == "ui-failed" { model.error = Copy("txt.common.offline_write") }
        if sample == "mention_limit" { model.mentionLimit = true }
        for (index, name) in ["9080c", "13b99", "9080c", "d70da", "9080c"].enumerated() {
            model.images[StorageImage(path: "sample-\(index)")] = Self.photos[name]
        }
        return model
    }
    var body: some View {
        if sample.hasPrefix("ui-") {
            gestureSample
        } else if ["map", "map-many", "expanded", "keyboard"].contains(sample) {
            MapSamples(sample: "map", chat: model)
                .overlay(alignment: .topLeading) { GestureTraceReadout() }
        } else {
            ZStack {
                Color(white: 22/255).ignoresSafeArea()
                if ["post", "arrival", "mine"].contains(sample), let row = model.messages.first {
                    ChatRow(message: row, model: model).frame(width: 356)
                } else {
                    if sample == "sending" { Color.clear }
                    else if sample == "empty" { ChatEmptyRow().frame(width: 356) }
                    else { ChatStatus(copy: statusCopy).frame(width: 363) }
                }
            }.preferredColorScheme(.dark)
        }
    }
    // 地図側の未完了PropertyAnimatorを含めず、同じChatPanelへ実際の指操作を送る。
    // 地図は実物のMapKit。業務データは既存Samplesと同じ合成データだけ。
    private var gestureSample: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                Map(initialPosition: .region(.init(center: .init(latitude: 35.7305, longitude: 139.711), span: .init(latitudeDelta: 0.006, longitudeDelta: 0.006))))
                    .onMapCameraChange(frequency: .continuous) { context in
                        GestureTrace.shared.record(["cameraLatitude": context.region.center.latitude, "cameraLongitude": context.region.center.longitude])
                    }
                ChatPanel(model: model)
                    .frame(height: model.expanded ? max(0, geometry.size.height - 132 - (model.keyboard ? 0 : ComponentStyle.tabHeight)) : min(297.323, geometry.size.height - 132))
                    .padding(.bottom, model.keyboard ? 0 : ComponentStyle.tabHeight)
                if !model.keyboard { TabBar(selected: .map, hasNotifications: false) { _ in } }
            }
            .overlay(alignment: .topTrailing) {
                if sample == "ui-many" {
                    Button {
                        guard let last = model.messages.last, case .object(var value) = last.value else { return }
                        value["id"] = .string("incoming-sample")
                        if let row = ChatMessage(.object(value)) { model.messages.append(row); model.newMessages = true }
                    } label: { Image(systemName: "plus.bubble").padding() }
                    .accessibilityIdentifier("sample.chat.incoming").padding(.top, 65)
                }
            }
            .overlay(alignment: .topLeading) { GestureTraceReadout() }
        }.ignoresSafeArea(.container).preferredColorScheme(.dark)
    }
    private var statusCopy: Copy {
        switch sample {
        case "sending": Copy("txt.common.saving")
        case "send_failed": Copy("txt.common.offline_write")
        case "restricted": model.restrictionCopy
        case "mention_limit": Copy("txt.chat.mention_limit", String(ChatRules.mentionLimit))
        default: Copy("txt.chat.empty")
        }
    }
    // Figma の写真見本。Debug のデータだけに含める。
    static let photos: [String: UIImage] = samplePhotos()
    private static func samplePhotos() -> [String: UIImage] { ["9080c": UIImage(data: Data(base64Encoded: "")!)!,"13b99": UIImage(data: Data(base64Encoded: "")!)!,"d70da": UIImage(data: Data(base64Encoded: "")!)!] }
}
#endif
