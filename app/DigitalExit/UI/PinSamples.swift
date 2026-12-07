#if DEBUG
import SwiftUI
import Observation

@MainActor struct PinSamples: View {
    static var requested: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--p32-sample"), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }
    let sample: String
    @State var model: PinPresentation
    @State var map: MapPresentation
    @State private var uiAPI: PinSampleAPI
    init(sample: String) {
        self.sample = sample
        let uiAPI = PinSampleAPI()
        _uiAPI = State(initialValue: uiAPI)
        let interactive = sample.hasSuffix("-ui")
        let model = PinPresentation(now: UITestSampleSupport.fixedNow ?? Date(), api: { op, _ in
            guard interactive, op == "street_get" else { throw ClientFailure.offline }
            return uiAPI.street
        }, submit: { _, _ in
            uiAPI.writes += 1
            throw ClientFailure.offline
        })
        let map = MapPresentation(visit: nil, locator: MapLocator(source: PhoneLocationSource()), clock: UITestSampleSupport.clock, fetch: { _ in throw ClientFailure.offline })
        let vertices: [GeoCoordinate] = [.init(latitude: 35.729, longitude: 139.709), .init(latitude: 35.729, longitude: 139.713), .init(latitude: 35.732, longitude: 139.713), .init(latitude: 35.732, longitude: 139.709)]
        let area = try! StreetArea(version: 1, vertices: vertices)
        model.street = .object(["area_version": .number(1), "area": .array(vertices.map(\.json)), "stickers": .array(vertices.map(\.json))])
        uiAPI.street = model.street ?? .null
        let date = ISO8601DateFormatter(); date.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let person: JSONValue = .object(["id": .string("sample-person"), "name": .string("nyan_x"), "avatar_path": .string("sample-photo")])
        let people = (0..<5).map { i in JSONValue.object(["id": .string("sample-person-\(i)"), "name": .string(["あおい", "そら", "momo", "sample", "nyan_x"][i]), "avatar_path": .string(i % 2 == 0 ? "sample-photo" : "sample-guest")]) }
        func pin(_ id: Int, _ state: String, _ recruiting: Bool, _ body: String) -> PinRecord {
            PinRecord(value: .object(["id": .string("sample-pin-\(id)"), "version": .number(1), "host": person, "body": .string(body), "place": GeoCoordinate(latitude: area.reviewCoordinate.latitude + (id == 1 ? 0.0008 : id == 2 ? -0.0007 : 0), longitude: area.reviewCoordinate.longitude).json,
                "recruiting": .bool(recruiting), "capacity": .number(7), "counts": .object(["arrived": .number(5), "planned": .number(0)]),
                "arrived": .array(people), "planned": .array([people[1]]), "my_state": .string(state), "created_at": .string(date.string(from: model.now)), "expires_at": .string(date.string(from: model.now.addingTimeInterval(4800)))]))
        }
        model.pins = [pin(1, "host", true, "初めての人も歓迎"), pin(2, "none", true, "暇だから誰か話そ〜"), pin(3, "none", false, "明日の20:00ごろから居ます"), pin(4, "planned", true, "初めての人も歓迎")]
        if sample.hasPrefix("home-"), sample.hasSuffix("-empty") {
            let section = String(sample.dropFirst(5).dropLast(6))
            model.pins.removeAll { $0.section.rawValue == section }
        }
        model.draftHost = person
        model.homeLoad = .ready(true); model.remaining = 10
        model.images[StorageImage(path: "sample-photo")] = Self.hostPhoto
        model.images[StorageImage(path: "sample-guest")] = Self.guestPhoto
        model.selected = pin(5, "host", true, "公園まで散歩しませんか")
        if sample.hasPrefix("pin-main-") {
            let state = String(sample.dropFirst("pin-main-".count))
            model.selected = pin(5, state == "edit" ? "host" : state == "arrive" ? "planned" : state == "leave" ? "arrived" : "none", state != "none", "公園まで散歩しませんか")
            if state == "full", case .object(var value) = model.selected?.value { value["capacity"] = .number(1); model.selected = PinRecord(value: .object(value)) }
            if state == "working" { model.working = true }
        }
        model.detailLoad = .ready(true)
        model.surface = sample.hasPrefix("home") ? .none : sample.hasPrefix("pin_edit") ? .edit : sample.hasPrefix("pin_place") ? .place : .detail
        model.joined = sample.hasPrefix("pin_joined"); model.joinedUnknown = sample == "pin_joined-unknown"
        model.sheetLevel = sample == "pin-expanded" ? .full : model.surface == .detail ? .threeQuarter : .half
        model.draft = PinDraft(); model.draft.recruiting = true; model.draft.capacityEnabled = true; model.draft.capacity = 4; model.draft.durationEnabled = true; model.draft.durationIndex = PinRules.durations.count - 1
        if sample == "pin_edit-editing" || sample == "pin_edit-delete" { model.draft = PinDraft(pin: model.selected); model.draft.capacity = 4 }
        if sample == "pin_edit-delete" { model.deleteVisible = true }
        if sample == "pin_edit-expanded" { model.counter = "duration"; model.draft.durationIndex = 0 }
        if sample == "pin_edit-capacity-expanded" { model.counter = "capacity" }
        if sample == "pin-no-planned", case .object(var value) = model.selected?.value {
            value["planned"] = .array([]); model.selected = PinRecord(value: .object(value))
        }
        if model.counter != nil { model.sheetLevel = .threeQuarter }
        if sample == "pin_edit-saving" { model.working = true; model.expanded = true }
        if sample.hasPrefix("pin_place") {
            model.draft.body = "初めての人も歓迎"; model.placeCenter = area.reviewCoordinate
            if sample != "pin_place-before" { model.candidate = area.reviewCoordinate }
            if sample == "pin_place-outside" { model.candidate = .init(latitude: vertices[0].latitude - 0.0001, longitude: area.reviewCoordinate.longitude) }
        }
        if sample == "home-empty" { model.pins = []; model.homeLoad = .empty(Copy("txt.home.empty")) }
        if sample == "home-error" { model.pins = []; model.homeLoad = .error(Copy("txt.common.failed")); model.homeNotice = Copy("txt.common.failed") }
        if sample == "pin-gone" { model.errorWord = "not_found"; model.notice = Copy("txt.pin.gone") }
        if sample == "pin-error" { model.errorWord = "request_failed"; model.notice = Copy("txt.common.failed") }
        if sample.hasPrefix("pin_edit-") {
            let word = String(sample.dropFirst("pin_edit-".count))
            let keys = ["area_unpublished":"txt.map.area_unpublished", "restricted":"txt.common.restricted", "offline":"txt.common.offline_write", "daily_limit":"txt.err.daily_limit", "active_limit":"txt.err.active_limit", "recruit_limit":"txt.err.recruit_limit", "version_conflict":"txt.err.version_conflict", "invalid":"txt.common.failed"]
            if let key = keys[word] {
                model.expanded = false
                model.errorWord = word == "restricted" ? "posting_restricted" : word == "invalid" ? "invalid_input" : word
                model.notice = Copy(key, word == "daily_limit" ? String(PinRules.daily) : word == "active_limit" ? String(PinRules.active) : "12/5 9:00")
            }
        }
        map.street = model.street; map.pins = .object(["pins": .array(model.pins.prefix(2).map(\.value))]); map.images = model.images
        map.presence = .object(["count": .number(23), "groups": .array([])]); map.load = .ready(true); map.sampleState = .observing; map.sampleJoined = true
        if sample == "pin_edit-area_unpublished" { model.street = .object(["area": .null]) }
        _model = State(initialValue: model); _map = State(initialValue: map)
    }
    private static let hostPhoto = UIImage(data: Data(base64Encoded: "")!)!
    private static let guestPhoto = UIImage(data: Data(base64Encoded: "")!)!
    var body: some View {
        Group {
            if sample.hasPrefix("home") {
                HomeScreen(model: model, create: { if sample.hasSuffix("-ui") { uiAPI.creates += 1 } }, open: { _ in }, bottomBar: AnyView(TabBar(selected: .home, hasNotifications: false) { _ in }))
            } else if sample == "pin_place-dragging" { PinPlace(model: model, sampleDragging: true) }
            else { MapScreen(model: map, pins: model) }
        }.ignoresSafeArea().preferredColorScheme(sample.hasPrefix("home") ? .light : .dark)
            .overlay(alignment: .topLeading) { GestureTraceReadout() }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { notification in
                if let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
                    GestureTrace.shared.record(["keyboardTop": Double(frame.minY)])
                }
            }
            .onChange(of: uiState, initial: true) { _, values in
                GestureTrace.shared.record(Dictionary(uniqueKeysWithValues: zip(["counter", "capacity", "duration", "level", "keyboard", "writes", "surface", "creates"], values)))
            }
    }
    private var uiState: [Double] {
        [model.counter == "capacity" ? 1 : model.counter == "duration" ? 2 : 0,
         Double(model.draft.capacity), Double(model.draft.durationIndex),
         model.sheetLevel == .half ? 0.5 : model.sheetLevel == .threeQuarter ? 0.75 : 1,
         model.editingBody ? 1 : 0, Double(uiAPI.writes), model.surface == .detail ? 1 : model.surface == .edit ? 2 : 0, Double(uiAPI.creates)]
    }
}
@MainActor @Observable private final class PinSampleAPI {
    var street: JSONValue = .null
    var writes = 0
    var creates = 0
}
#endif
