#if DEBUG
import SwiftUI

struct OperatorSamples: View {
    static var requested: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--p35-sample"), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }
    @State private var model: OperatorPresentation
    static let person: JSONValue = .object(["id": .string("sample"), "name": .string("あおい"), "avatar_path": .string("avatar")])
    static let member: JSONValue = .object(["person": person, "status": .string("active"), "restricted_until": .string("2026-12-03T09:00:00.000Z"), "weekly_limit": .number(10), "invite_paused": .bool(false)])
    static let report: JSONValue = .object(["id": .string("sample-report"), "target_kind": .string("avatar"), "reason": .string("spam"), "created_at": .string("2026-12-03T05:08:00.000Z"), "reporter": person, "target_person": person, "state": .string("open"), "evidence": .object(["bucket": .string("avatars"), "path": .string("avatar"), "version": .number(1)])])
    static let invite: JSONValue = .object(["id": .string("sample-invite"), "issuer": person, "recipient": person, "state": .string("usable"), "created_at": .string("2026-12-03T05:08:00.000Z")])
    // 既存の街の範囲の合成見本を共用する。実際の位置は使わない。
    static var street: JSONValue { .object(["area_version": .number(1), "area": .array([
        GeoCoordinate(latitude: 35.729, longitude: 139.709).json, GeoCoordinate(latitude: 35.729, longitude: 139.713).json,
        GeoCoordinate(latitude: 35.732, longitude: 139.713).json, GeoCoordinate(latitude: 35.732, longitude: 139.709).json]), "stickers": .array([])]) }
    static func sticker(_ state: String) -> JSONValue {
        .object(["id": .string("00000000-0000-0000-0000-000000000035"), "sticker_id": .string("DX1-" + String(repeating: "A", count: StickerRecord.identifierLength)), "name": .string("sample 1"), "place": street["area"].list.first ?? .null, "state": .string(state)])
    }
    init(sample: String) {
        let pieces = sample.split(separator: "-", maxSplits: 1).map(String.init)
        let screen = OperatorPresentation.Screen(rawValue: pieces[0]) ?? .op_home
        let state = pieces.count > 1 ? pieces[1] : ""
        let stickerState = ["registered", "verified_locked", "installed", "published", "suspended", "replaced"].contains(state) ? state : "registered"
        let row = Self.sticker(screen == .op_stickers ? "published" : stickerState)
        let model = OperatorPresentation(allowed: { true }, offline: { false }, api: { op, _ in
            if state == "error" { throw ClientFailure.offline }
            switch op {
            case "op_members": return .object(["members": .array([Self.member])])
            case "op_reports": return .object(["reports": .array([Self.report]), "has_more": .bool(false)])
            case "op_report_get": return Self.report
            case "op_invites": return .object(["invites": .array([Self.invite])])
            case "op_stickers": return .object(["stickers": .array([row]), "area_version": .number(1)])
            case "street_get": return Self.street
            case "op_filter_words": return .object(["words": .array([.string("sample")])])
            case "policy_get": return .object(["version": .string("1")])
            default: return .null
            }
        }, submit: { _ in .null }, writer: { nil })
        model.open(screen, row: screen == .op_member ? Self.member : screen == .op_report ? Self.report : row)
        model.images["avatar"] = SettingsSamples.sampleImage
        if state != "error" { model.street = Self.street }
        if screen == .op_place {
            model.placeCenter = try? StreetArea(response: Self.street).reviewCoordinate
            model.candidate = model.placeCenter
        }
        if ["suspend", "unsuspend", "replace", "publish", "confirm"].contains(state) {
            model.reason = "確認用"
            if screen == .op_member {
                if state == "unsuspend" { model.selected = .object(["person": Self.person, "status": .string("suspended")]) }
                model.askSuspend()
            } else if screen == .op_sticker { model.askSticker(state == "replace") }
            else if screen == .op_stickers { model.preview = .object(["area": Self.street["area"]]); model.previewIDs = model.selectedIDs; model.askPublish() }
            else { model.newVersion = "2"; model.askPolicy() }
        }
        _model = State(initialValue: model)
    }
    var body: some View {
        OperatorScreens(model: model, bottomBar: AnyView(TabBar(selected: .settings, hasNotifications: false) { _ in }))
    }
}
#endif
