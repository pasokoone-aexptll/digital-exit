import SwiftUI
import Observation

// 文は Localizable.strings だけが持つ。差し込みは出現順に渡す。
struct Copy: Equatable {
    let key: String
    var arguments: [String] = []
    init(_ key: String, _ arguments: String...) { self.key = key; self.arguments = arguments }
    var text: String {
        var value = NSLocalizedString(key, comment: "")
        for (index, argument) in arguments.enumerated() {
            value = value.replacingOccurrences(of: "{\(index)}", with: argument)
        }
        return value
    }
}

struct CopyText: View {
    let copy: Copy
    init(_ copy: Copy) { self.copy = copy }
    var body: some View { Text(verbatim: copy.text) }
}

// 画面側が取得して渡す。失敗時も、前の内容を値として保持する。
enum LoadPresentation<Value> {
    case loading, ready(Value), empty(Copy), offline(Value), offlineEmpty(Copy), error(Copy)
    var stateKey: String {
        switch self {
        case .loading: "st.loading"
        case .ready: "st.ready"
        case .empty: "st.empty"
        case .offline, .offlineEmpty: "st.offline"
        case .error: "st.error"
        }
    }
    var value: Value? {
        switch self { case .ready(let value), .offline(let value): value; default: nil }
    }
    mutating func failed() {
        switch self {
        case .empty(let copy), .offlineEmpty(let copy): self = .offlineEmpty(copy)
        default:
            if let value { self = .offline(value) } else { self = .error(Copy("txt.common.failed")) }
        }
    }
}

struct LoadContent<Value, Content: View>: View {
    let state: LoadPresentation<Value>
    let retry: () -> Void
    @ViewBuilder let content: (Value) -> Content
    var body: some View {
        VStack {
            switch state {
            case .loading: ProgressView()
            case .ready(let value): content(value)
            case .empty(let copy): CopyText(copy)
            case .offline(let value):
                Toast(copy: Copy("txt.common.offline_read"), retry: retry)
                content(value)
            case .offlineEmpty(let copy):
                Toast(copy: Copy("txt.common.offline_read"), retry: retry)
                CopyText(copy)
            case .error(let copy): Toast(copy: copy, retry: retry)
            }
        }.accessibilityIdentifier(state.stateKey)
    }
}

@MainActor @Observable final class WritePresentation {
    private(set) var message: Copy?
    // キューは持たない。復帰しても呼ぶ側から明示的に押すまで送らない。
    func perform(offline: Bool, action: () -> Void) {
        guard !offline else { message = Copy("txt.common.offline_write"); return }
        message = nil; action()
    }
}

enum MemberTab: String, CaseIterable {
    case home, map, inbox, settings
    var identifier: String {
        switch self {
        case .home: "tab.home"
        case .map: "tab.map"
        case .inbox: "tab.inbox"
        case .settings: "tab.settings"
        }
    }
    var label: Copy {
        switch self {
        case .home: Copy("txt.tab.home")
        case .map: Copy("txt.tab.map")
        case .inbox: Copy("txt.tab.inbox")
        case .settings: Copy("txt.tab.settings")
        }
    }
}

@MainActor @Observable final class MemberTabs {
    var selected: MemberTab = .home
    private var lastPushRevision: UUID?
    func receive(_ push: PushCoordinator?) {
        guard let push, push.destination == .notifications,
              lastPushRevision != push.refreshNotifications else { return }
        lastPushRevision = push.refreshNotifications; selected = .inbox
    }
    static func hasNotifications(_ value: JSONValue?) -> Bool {
        guard let value, case .array(let items) = value["items"] else { return false }
        return !items.isEmpty
    }
}

struct MemberTabsView: View {
    @State private var tabs = MemberTabs()
    let signals: SignalState
    let push: PushCoordinator?
    var session: AppSession? = nil
    var body: some View {
        TabContainer(selection: $tabs.selected, hasNotifications: MemberTabs.hasNotifications(signals.notifications), session: session)
            .onChange(of: push?.refreshNotifications, initial: true) { _, _ in
                tabs.receive(push); push?.mapVisible = tabs.selected == .map
            }
            .onChange(of: tabs.selected, initial: true) { _, next in
                signals.mapVisible = next == .map; push?.mapVisible = next == .map
            }
            .onDisappear { signals.mapVisible = false; push?.mapVisible = false }
            .task(id: push != nil) { await signals.refreshNotifications() }
    }
}

// Storage の同じパスを上書きしても、版ごとに取得・表示を分ける。
struct StorageImage: Hashable {
    let bucket: String
    let path: String
    let version: String?

    init(bucket: String = "avatars", path: String, version: String? = nil) {
        self.bucket = bucket; self.path = path; self.version = version
    }

    func url(base: URL) -> URL {
        var components = URLComponents(url: base.appendingPathComponent("storage/v1/object/authenticated/\(bucket)/\(path)"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "v", value: version ?? "")]
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url!
    }
}

extension JSONValue {
    func storageImage(_ prefix: String = "avatar", bucket: String = "avatars") -> StorageImage? {
        let pathKey = prefix.isEmpty ? "path" : prefix + "_path"
        let versionKey = prefix.isEmpty ? "version" : prefix + "_version"
        guard let path = self[pathKey].string else { return nil }
        return StorageImage(bucket: bucket, path: path, version: self[versionKey].string)
    }
}
