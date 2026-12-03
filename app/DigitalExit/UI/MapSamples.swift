#if DEBUG
import SwiftUI

@MainActor struct MapSamples: View {
    static var requested: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--p30-sample"), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }
    let sample: String
    @State private var model: MapPresentation
    init(sample: String) {
        self.sample = sample
        let model = MapPresentation(visit: nil, locator: MapLocator(source: PhoneLocationSource()), fetch: { _ in throw ClientFailure.offline })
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
            .object(["center": point(center), "members": .array((0..<4).map { _ in .object(["icon_id": .id(UUID()), "icon_path": .null, "icon_version": .number(1), "expires_at": .string(expiry)]) })])
        ])])
        model.pins = .object(["pins": .array([
            .object(["id": .id(UUID()), "place": point(.init(latitude: vertices[2].latitude, longitude: center.longitude)), "body": .string(""),
                     "host": .object(["name": .string("sample"), "avatar_path": .string("sample-photo")]), "recruiting": .bool(true), "capacity": .number(12), "counts": .object(["arrived": .number(0)]), "expires_at": .string(expiry)]),
            .object(["id": .id(UUID()), "place": point(.init(latitude: center.latitude, longitude: vertices[0].longitude)), "body": .string(""),
                     "host": .object(["name": .string("sample"), "avatar_path": .string("sample-photo")]), "recruiting": .bool(false), "expires_at": .string(expiry)])
        ])])
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        model.images["sample-photo"] = UIGraphicsImageRenderer(size: CGSize(width: 78, height: 78), format: format).image { context in
            UIColor.systemTeal.setFill(); context.fill(CGRect(x: 0, y: 0, width: 78, height: 78))
        }
        model.load = .ready(true)
        model.sampleState = sample == "map-ghost" ? .ghost : sample == "map-other_device" ? .otherDevice : sample == "map-not_joined" || sample == "map-off" ? .notJoined : .observing
        model.sampleJoined = !sample.hasPrefix("entry") && !["map-not_joined", "map-off", "map-other_device", "exit_dialog"].contains(sample)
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
        }
        _model = State(initialValue: model)
    }
    var body: some View {
        MapScreen(model: model, review: sample == "entry-review", bottomBar: AnyView(TabBar(selected: .map, hasNotifications: false) { _ in }))
            .ignoresSafeArea()
    }
}
#endif
