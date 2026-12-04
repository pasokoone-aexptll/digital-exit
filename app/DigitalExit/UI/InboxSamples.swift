#if DEBUG
import SwiftUI

struct InboxSamples: View {
    static var requested: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--p33-sample"), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }
    let sample: String
    @State private var model: InboxPresentation
    @State private var push: InboxPushPresentation
    private let now = ServerClock.date(.string("2026-12-04T00:05:00.000Z"))!
    init(sample: String) {
        self.sample = sample
        let signals = SignalState()
        _model = State(initialValue: InboxPresentation(signals: signals, api: { _, _ in .object(["acked": .bool(true)]) }))
        _push = State(initialValue: InboxPushPresentation(status: { sample == "inbox" ? .denied : .allowed }, request: { true }, settings: {}, register: {}))
    }
    var body: some View {
        InboxScreen(model: model, push: push, openTarget: {}, bottomBar: AnyView(TabBar(selected: .inbox, hasNotifications: !model.items.isEmpty) { _ in }), now: now,
                    initialScrollDay: sample == "scroll" ? Calendar.current.startOfDay(for: now.addingTimeInterval(-3 * 86400)) : nil)
            .task {
                func item(_ id: String, _ kind: String, _ date: String) -> JSONValue {
                    .object(["id": .string(id), "kind": .string(kind), "created_at": .string(date), "pin_id": .null, "pin_body": .null,
                             "message_id": kind == "mention" ? .string("sample-message") : .null,
                             "actor": .object(["name": .string("あおい"), "avatar_path": .string("sample")])])
                }
                let list = [item("sample-1", "pin_deleted", "2026-12-04T00:05:00.000Z"), item("sample-2", "pin_changed", "2026-12-01T00:05:00.000Z"), item("sample-3", "pin_changed", "2026-12-01T00:04:00.000Z"), item("sample-4", "mention", "2026-12-01T00:03:00.000Z")]
                model.signals.fetchNotifications = {
                    if sample == "error" { throw ClientFailure.offline }
                    return .object(["items": .array(sample == "empty" ? [] : list)])
                }
                await model.refresh(); await push.refresh()
                model.images[StorageImage(path: "sample")] = UIImage(data: Data(base64Encoded: "")!)
                if sample == "detail" { model.open(InboxItem(value: list[0])) }
                if sample == "mention" { model.open(InboxItem(value: list[3])) }
            }
    }
}
#endif
