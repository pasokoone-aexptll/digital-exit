#if DEBUG
import SwiftUI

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
        let count = sample == "short" ? 1 : sample == "expanded" ? 13 : 5
        for index in 0..<count {
            let arrival = sample == "arrival" || (sample != "post" && sample != "mine" && index % 5 == 2)
            let person: JSONValue = .object(["id": .string("sample-\(index)"), "name": .string("あおい"), "avatar_path": .string("sample-\(index % 5)")])
            let row: JSONValue = .object(["id": .string("row-\(index)"), "kind": .string(arrival ? "arrival" : "post"), "author": person,
                "mine": .bool(sample == "mine"), "body": arrival ? .null : .string("@あおい 公園のベンチにいます。"),
                "mentions": .array([.object(["person": person, "name_at_send": .string("あおい")])]), "created_at": date,
                "level_since": index % 5 == 0 ? since : .null])
            model.messages.append(ChatMessage(row)!)
        }
        model.expanded = sample == "expanded"; model.keyboard = sample == "keyboard"
        model.newMessages = sample == "map"
        if sample == "empty" { model.messages = []; model.load = .empty(Copy("txt.chat.empty")) }
        if sample == "sending" { model.sending = true }
        if sample == "multiline" { model.body = Array(repeating: Copy("txt.chat.input_placeholder").text, count: 3).joined(separator: "\n") }
        if sample == "send_failed" { model.error = Copy("txt.common.offline_write") }
        if sample == "mention_limit" { model.mentionLimit = true }
        for (index, name) in ["9080c", "13b99", "9080c", "d70da", "9080c"].enumerated() {
            model.images[StorageImage(path: "sample-\(index)")] = Self.photos[name]
        }
        return model
    }
    var body: some View {
        if ["map", "expanded", "keyboard", "empty", "sending", "short", "multiline"].contains(sample) {
            MapSamples(sample: "map", chat: model)
        } else {
            ZStack {
                Color(white: 22/255).ignoresSafeArea()
                if ["post", "arrival", "mine"].contains(sample), let row = model.messages.first {
                    ChatRow(message: row, model: model).frame(width: 356)
                } else {
                    if sample == "empty" { ChatEmptyRow().frame(width: 356) }
                    else { ChatStatus(copy: statusCopy).frame(width: 363) }
                }
            }.preferredColorScheme(.dark)
        }
    }
    private var statusCopy: Copy {
        switch sample {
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
