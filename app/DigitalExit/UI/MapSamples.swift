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
    private static let hostPhoto = UIImage(data: Data(base64Encoded: """
        /9j/4AAQSkZJRgABAQAASABIAAD/4QBMRXhpZgAATU0AKgAAAAgAAYdpAAQAAAABAAAAGgAAAAAAA6ABAAMAAAABAAEAAKACAAQA
        AAABAAAAnKADAAQAAAABAAAAnAAAAAD/wAARCACcAJwDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL
        /8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3
        ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXG
        x8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgEC
        BAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZH
        SElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU
        1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9sAQwACAgICAgIDAgIDBAMDAwQFBAQEBAUHBQUFBQUHCAcHBwcHBwgICAgICAgICgoK
        CgoKCwsLCwsNDQ0NDQ0NDQ0N/9sAQwECAgIDAwMGAwMGDQkHCQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0N
        DQ0NDQ0NDQ0NDQ0N/90ABAAK/9oADAMBAAIRAxEAPwD4G+Hthb6xr0V1fKJLHThJqN4pOA0NoA4X/gcuxffOK6rQprq91qTUJSWv
        tSnaJHJzs8z55XPsOg/GuZ8GI2n+ANUuuBLq19Bp0R9YoF86UfQu0YP/AOqvSvh5pxn1S4vwCUsEFtGexbBMh/z2Nd1LWTZ/T3h7
        lao4CNTrN3+R6lJJDA1npcAPkQAKo/2I8dfqxzXQ6tOLtPs8CfIiCR/Y1zVrA0l1dXLglV2Rpj+9/F/OvoL4N+Ao/F+tNBfbjY28
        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
        """, options: .ignoreUnknownCharacters)!)!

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
