#if DEBUG
import SwiftUI

@MainActor struct MapSamples: View {
    static var requested: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--p30-sample"), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }
    let sample: String
    var chat: ChatPresentation?
    @State private var model: MapPresentation
    @State private var pins: PinPresentation?
    init(sample: String, chat: ChatPresentation? = nil) {
        self.sample = sample; self.chat = sample == "map-camera" ? nil : chat ?? ChatSamples.makeModel()
        let source: any LocationSource = sample == "map-review" ? MapSampleLocationSource() : PhoneLocationSource()
        let model = MapPresentation(visit: nil, locator: MapLocator(source: source), clock: UITestSampleSupport.clock, fetch: { _ in throw ClientFailure.offline }, feedback: { success in
            GestureTrace.shared.record(["haptic": success ? 2 : 1])
            if success { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            else { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        })
        // 公開範囲の合成見本。端末の位置・利用者の投稿を使わない。
        let vertices: [GeoCoordinate] = [.init(latitude: 35.729, longitude: 139.709), .init(latitude: 35.729, longitude: 139.713),
                                        .init(latitude: 35.732, longitude: 139.713), .init(latitude: 35.732, longitude: 139.709)]
        func point(_ value: GeoCoordinate) -> JSONValue { .object(["lat": .number(value.latitude), "lon": .number(value.longitude)]) }
        let center = GeoCoordinate(latitude: (vertices[0].latitude + vertices[2].latitude)/2, longitude: (vertices[0].longitude + vertices[2].longitude)/2)
        let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let expiry = formatter.string(from: model.now.addingTimeInterval(MapRules.presenceLifetime))
        model.street = .object(["area_version": .number(1), "area": sample == "map-area_unpublished" ? .null : .array(vertices.map(point)),
                                "stickers": .array(vertices.map(point)), "my_visit_count": .number(3)])
        model.presence = sample == "map-unknown" ? nil : .object(["count": .number(23), "groups": .array([
            .object(["center": point(.init(latitude: center.latitude + 0.0006, longitude: center.longitude + 0.0012)), "members": .array((0..<4).map { index in .object(["icon_id": .id(UUID()), "icon_path": .string("sample-presence-\(index)"), "icon_version": .number(1), "expires_at": .string(expiry)]) })])
        ])])
        model.pins = .object(["pins": .array([
            .object(["id": .id(UUID()), "place": point(.init(latitude: center.latitude + 0.0009, longitude: center.longitude)), "body": .string("初めての人も歓迎"),
                     "host": .object(["name": .string("nyan_x"), "avatar_path": .string("sample-photo")]), "recruiting": .bool(true), "capacity": .number(12), "arrived": .array((0..<3).map { .object(["avatar_path": .string("sample-arrived-\($0)")]) }), "counts": .object(["arrived": .number(5)]), "expires_at": .string(expiry)]),
            .object(["id": .id(UUID()), "place": point(.init(latitude: center.latitude - 0.0009, longitude: center.longitude - 0.0011)), "body": .string("警察なんか多い"),
                     "host": .object(["name": .string("momo"), "avatar_path": .string("sample-photo")]), "recruiting": .bool(false), "expires_at": .string(expiry)])
        ])])
        if sample == "map-camera" {
            model.pins = .object(["pins": .array([])])
            model.presence = .object(["count": .number(23), "groups": .array([])])
        }
        model.images[StorageImage(path: "sample-photo")] = Self.hostPhoto
        for (index, photo) in [ChatSamples.photos["9080c"], Self.hostPhoto, ChatSamples.photos["13b99"], ChatSamples.photos["d70da"]].enumerated() {
            model.images[StorageImage(bucket: "street-icons", path: "sample-presence-\(index)")] = photo
        }
        for (index, name) in ["9080c", "13b99", "9080c"].enumerated() { model.images[StorageImage(path: "sample-arrived-\(index)")] = ChatSamples.photos[name] }
        model.load = .ready(true)
        model.sampleState = sample == "map-ghost" ? .ghost : sample == "map-other_device" ? .otherDevice : sample == "map-not_joined" || sample == "map-off" ? .notJoined : .observing
        model.sampleJoined = !sample.hasPrefix("entry") && !["map-not_joined", "map-off", "map-other_device", "exit_dialog"].contains(sample)
        if sample == "map-pin-toast" { model.overlayToast = Copy("txt.pin.place_outside") }
        if sample == "map-working" { model.entryBusy = true }
        if sample == "map-presence_expanded" { model.expand(0) }
        if sample == "map-offline" { model.notice = Copy("txt.state.offline"); model.load = .offline(true) }
        if sample == "map-locate_failed" { model.notice = Copy("txt.map.locate_failed"); model.locateFailed = true }
        if sample == "exit_dialog" { model.exitVisible = true }
        if sample.hasPrefix("entry") {
            let state = sample == "entry" ? "reading" : String(sample.dropFirst("entry-".count))
            model.entryVisible = true; model.entryStatus = "entry.st." + state
            let copies = ["reading": "txt.entry.reading", "success": "txt.entry.success", "nfc_failed": "txt.entry.nfc_failed", "network_failed": "txt.entry.network_failed", "location_denied": "txt.entry.location_denied", "review": "txt.entry.review_note"]
            model.entryCopy = Copy(copies[state] ?? "txt.entry.reading")
            if ["reading", "success", "network_failed"].contains(state) { model.sampleStickerName = "こもれび通り 1" }
        }
        var fixture: PinPresentation?
        if ["map-editor", "map-pins", "map-placement"].contains(sample) {
            let street = model.street ?? .null
            let value = PinPresentation(now: model.now, api: { command, _ in
                if command == "street_get" { return street }
                throw ClientFailure.offline
            }, submit: { _, _ in throw ClientFailure.offline })
            value.street = street; value.images = model.images
            value.draftHost = model.activePins.first?["host"] ?? .null
            value.draft.body = "初めての人も歓迎"
            value.draft.recruiting = false
            value.surface = sample == "map-pins" ? .none : sample == "map-placement" ? .place : .edit
            value.placeCenter = center
            fixture = value
        }
        _pins = State(initialValue: fixture)
        _model = State(initialValue: model)
    }
    // Figma のホスト見本画像（0bd97.png）。Debug にだけコンパイルする。
    private static let hostPhoto = UIImage(named: "icon-art-1")!

    var body: some View {
        MapScreen(model: model, chat: chat, pins: pins, review: sample == "entry-review" || sample == "map-review", bottomBar: AnyView(TabBar(selected: .map, hasNotifications: false) { _ in }))
            .ignoresSafeArea(.container)
            .task {
                guard sample == "map-refresh" else { return }
                var revision = 0
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(3))
                    guard !Task.isCancelled else { return }
                    model.load = .offline(true)
                    model.sampleState = .ghost
                    revision += 1
                    if case .object(var presence) = model.presence {
                        presence["count"] = .number(Double(23 + revision))
                        model.presence = .object(presence)
                    }
                    GestureTrace.shared.record(["refresh": Double(revision)])
                    try? await Task.sleep(for: .milliseconds(100))
                    model.load = .ready(true)
                    model.sampleState = .observing
                }
            }
    }
}
// 現在地ボタンのUIテスト用。端末の位置許可や実際の位置には依存しない。
@MainActor private final class MapSampleLocationSource: LocationSource {
    func requestPermission() async -> Bool { true }
    func cancelPermissionRequest() {}
    func updates(background: Bool) -> AsyncStream<LocationEvent> { AsyncStream { $0.finish() } }
    func suspend() {}
    func stop() {}
}
#endif
