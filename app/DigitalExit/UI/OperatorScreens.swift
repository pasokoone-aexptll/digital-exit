import SwiftUI
import MapKit

struct OperatorScreens: View {
    @Bindable var model: OperatorPresentation
    var bottomBar: AnyView
    var body: some View {
        Group {
            if model.allowed() {
                if model.screen == .op_place { OperatorPlace(model: model) }
                else {
                    ZStack {
                        Color(white: 246/255)
                        VStack(spacing: 0) {
                            HStack {
                                Button(action: model.back) { Image(systemName: "chevron.left").frame(width: 42, height: 42) }.accessibilityLabel(Copy("txt.common.back").text)
                                Spacer()
                                Text(verbatim: model.screen == .op_home ? Copy("txt.settings.operator").text : model.screen.rawValue).font(ComponentStyle.rounded(18, .semibold))
                                Spacer(); Color.clear.frame(width: 42, height: 42)
                            }.padding(.horizontal, 25).padding(.top, 65)
                            ScrollView {
                                VStack(alignment: .leading, spacing: 20) {
                                    content
                                    status
                                }.padding(.horizontal, 25).padding(.top, topSpace).padding(.bottom, 25)
                            }.scrollDismissesKeyboard(.interactively)
                            bottomBar
                        }
                        if let confirmation = model.confirmation {
                            Color.black.opacity(0.25)
                            ConfirmDialog(title: confirmation.copy, detail: nil, yes: Copy("txt.common.done"), no: Copy("txt.common.cancel"), destructive: confirmation.destructive, stacked: true, compact: true,
                                          onConfirm: { Task { await model.confirm() } }, onCancel: model.cancelConfirm).offset(y: -20)
                        }
                    }.ignoresSafeArea().preferredColorScheme(.light)
                }
            }
        }.task(id: model.screen) { await model.refresh() }
    }
    private var topSpace: CGFloat {
        switch model.screen { case .op_home: 95; case .op_report, .op_stickers: 28; case .op_sticker_new: 68; case .op_sticker: 43; default: 53 }
    }
    private func title(_ key: String, copy: String? = nil) -> some View { Text(verbatim: copy.map { Copy($0).text } ?? key) }
    private func row(_ key: String, copy: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack { title(key, copy: copy).font(ComponentStyle.rounded(15)); Spacer(); Image("settings-arrow").resizable().frame(width: 24, height: 24) }
                .padding(.leading, 18).padding(.trailing, 35).frame(minHeight: 53).background(.white)
        }.buttonStyle(.plain).foregroundStyle(.black).accessibilityLabel(copy.map { Copy($0).text } ?? key)
    }
    private func field(_ key: String, text: Binding<String>, reason: Bool = false) -> some View {
        TextField("", text: text, prompt: reason ? Text(Copy("txt.op.reason_placeholder").text) : nil)
            .font(ComponentStyle.rounded(17, .semibold)).padding(.horizontal, 18).frame(height: 53).background(.white, in: .capsule)
            .autocorrectionDisabled().textInputAutocapitalization(.never).accessibilityLabel(reason ? Copy("txt.op.reason_placeholder").text : key)
    }
    private func action(_ key: String, copy: String? = nil, green: Bool = false, enabled: Bool = true, perform: @escaping () async -> Void) -> some View {
        Button { Task { await perform() } } label: { title(key, copy: copy).font(ComponentStyle.rounded(15, .semibold)).frame(maxWidth: .infinity).frame(height: 40) }
            .buttonStyle(.glassProminent).tint(green ? .green : .blue).disabled(!enabled || model.busy).accessibilityLabel(copy.map { Copy($0).text } ?? key)
    }
    private var status: some View {
        VStack(spacing: 12) {
            if let message = model.message { CopyText(message) }
            if model.busy { ProgressView() }
            switch model.load {
            case .loading: ProgressView()
            case .empty(let copy), .offlineEmpty(let copy): CopyText(copy)
            case .error(let copy): CopyText(copy).padding(.top, [.op_members, .op_reports, .op_invites].contains(model.screen) ? 365 : 160); Button { Task { await model.refresh() } } label: { CopyText(Copy("txt.common.retry")).frame(width: 170, height: 35) }.buttonStyle(.glassProminent).tint(.blue).padding(.top, 20)
            case .offline: CopyText(Copy("txt.common.offline_read"))
            default: EmptyView()
            }
            if model.hasMore { Button { Task { await model.refresh(more: true) } } label: { Image(systemName: "chevron.down").frame(width: 44, height: 44) }.accessibilityLabel(model.screen.rawValue + ".list.row") }
        }.font(ComponentStyle.rounded(14)).foregroundStyle(.gray).frame(maxWidth: .infinity).accessibilityIdentifier(model.load.stateKey)
    }
    @ViewBuilder private var content: some View {
        switch model.screen {
        case .op_home:
            VStack(spacing: 28) {
                VStack(spacing: 0) {
                    row("op_home.act.members", copy: "txt.op.home_members") { model.open(.op_members) }.accessibilityIdentifier("op_home.act.members")
                    row("op_home.act.reports", copy: "txt.op.home_reports") { model.open(.op_reports) }.accessibilityIdentifier("op_home.act.reports")
                    row("op_home.act.invites") { model.open(.op_invites) }.accessibilityIdentifier("op_home.act.invites")
                    row("op_home.act.stickers", copy: "txt.op.home_stickers") { model.open(.op_stickers) }.accessibilityIdentifier("op_home.act.stickers")
                    row("op_home.act.policy") { model.open(.op_policy) }.accessibilityIdentifier("op_home.act.policy")
                }.clipShape(.rect(cornerRadius: 25))
                row("op_home.act.filter") { model.open(.op_filter) }.clipShape(.capsule).accessibilityIdentifier("op_home.act.filter")
            }.accessibilityIdentifier("op_home")
        case .op_members: members.accessibilityIdentifier("op_members")
        case .op_member: member.accessibilityIdentifier("op_member")
        case .op_reports:
            VStack(spacing: 16) {
                Menu {
                    Button("op_reports.act.filter.open") { Task { await model.changeFilter("open") } }
                    Button("op_reports.act.filter.closed") { Task { await model.changeFilter("closed") } }
                } label: { title("op_reports.act.filter").frame(maxWidth: .infinity, alignment: .leading).padding(18).background(.white) }.foregroundStyle(.black).accessibilityIdentifier("op_reports.act.filter")
                ForEach(Array(model.rows.enumerated()), id: \.offset) { _, report in
                    VStack(alignment: .leading, spacing: 0) {
                        row("op_reports.list.row") { model.open(.op_report, row: report) }
                        Text(verbatim: [report["target_kind"].string, report["reason"].string, OperatorPresentation.dateTime(report["created_at"])].compactMap { $0 }.joined(separator: " · ")).font(ComponentStyle.rounded(12)).foregroundStyle(.gray)
                    }.background(.white, in: .rect(cornerRadius: 25)).accessibilityIdentifier("op_reports.list.row")
                }
            }.accessibilityIdentifier("op_reports")
        case .op_report: report.accessibilityIdentifier("op_report")
        case .op_invites: invites.accessibilityIdentifier("op_invites")
        case .op_stickers: stickers.accessibilityIdentifier("op_stickers")
        case .op_sticker_new:
            VStack(spacing: 20) {
                field("op_sticker_new.act.name", text: $model.name).accessibilityIdentifier("op_sticker_new.act.name")
                row("op_sticker_new.act.place") { Task { await model.beginPlace() } }.accessibilityIdentifier("op_sticker_new.act.place")
                locationPreview
                field("op_sticker_new.act.reason", text: $model.reason, reason: true).accessibilityIdentifier("op_sticker_new.act.reason")
                action("op_sticker_new.act.create", green: true, enabled: model.canSend && model.place != nil && !model.name.isEmpty) { await model.savePlace() }.padding(.top, 0).accessibilityIdentifier("op_sticker_new.act.create")
            }.accessibilityIdentifier("op_sticker_new")
        case .op_sticker: sticker.accessibilityIdentifier("op_sticker")
        case .op_filter:
            VStack(spacing: 20) {
                field("op_filter.act.reason", text: $model.reason, reason: true).accessibilityIdentifier("op_filter.act.reason")
                VStack(spacing: 0) {
                    ForEach(model.words, id: \.self) { word in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(verbatim: word).padding(18).accessibilityIdentifier("op_filter.words.row")
                            row("op_filter.words.row.act.remove") { model.words.removeAll { $0 == word } }.accessibilityIdentifier("op_filter.words.row.act.remove")
                        }
                    }
                }.background(.white, in: .rect(cornerRadius: 25))
                field("op_filter.act.add", text: $model.word).onSubmit(model.addWord).accessibilityIdentifier("op_filter.act.add")
                action("op_filter.act.save", copy: "txt.common.save", enabled: model.canSend) { await model.saveWords() }.accessibilityIdentifier("op_filter.act.save")
            }.accessibilityIdentifier("op_filter")
        case .op_policy:
            VStack(alignment: .leading, spacing: 20) {
                Text(verbatim: "op_policy.current_version · " + (model.load.value?["version"].string ?? "")).font(ComponentStyle.rounded(15, .semibold)).accessibilityIdentifier("op_policy.current_version")
                field("op_policy.act.new_version", text: $model.newVersion).accessibilityIdentifier("op_policy.act.new_version")
                field("op_policy.act.reason", text: $model.reason, reason: true).accessibilityIdentifier("op_policy.act.reason")
                action("op_policy.act.raise", green: true, enabled: model.canSend && !model.newVersion.isEmpty) { model.askPolicy() }.accessibilityIdentifier("op_policy.act.raise")
            }.accessibilityIdentifier("op_policy")
        case .op_place: EmptyView()
        }
    }
    private func person(_ value: JSONValue) -> some View {
        PersonChip(photo: value["avatar_path"].string.flatMap { model.images[$0] }.map { Image(uiImage: $0) } ?? Image(uiImage: UIImage()), name: value["name"].string ?? "", withdrawn: value["withdrawn"].bool, isSelf: false, nameColor: .gray, onSelect: {}, person: value)
    }
    private var members: some View {
        VStack(spacing: 16) {
            field("op_members.act.search", text: $model.query).onSubmit { Task { await model.search() } }.accessibilityIdentifier("op_members.act.search")
            ForEach(Array(model.rows.enumerated()), id: \.offset) { _, value in
                VStack(alignment: .leading, spacing: 8) {
                    person(value["person"]).frame(height: 42)
                    Text(verbatim: "op_members.list.row.status · " + (value["status"].string ?? "") + " · " + OperatorPresentation.dateTime(value["restricted_until"]))
                    Text(verbatim: "op_members.list.row.invites · " + String(Int(value["weekly_limit"].number ?? 0)))
                    Button { model.open(.op_member, row: value) } label: { Image("settings-arrow").resizable().frame(width: 24, height: 24) }.accessibilityLabel("op_members.list.row")
                }.font(ComponentStyle.rounded(12)).foregroundStyle(.gray).frame(maxWidth: .infinity, alignment: .leading).padding(16).background(.white, in: .rect(cornerRadius: 25)).accessibilityIdentifier("op_members.list.row")
            }
        }
    }
    private var member: some View {
        VStack(spacing: 20) {
            field("op_member.act.reason", text: $model.reason, reason: true).accessibilityIdentifier("op_member.act.reason")
            VStack(spacing: 0) {
                row("op_member.act.suspend", action: model.askSuspend).disabled(!model.canSend).accessibilityIdentifier("op_member.act.suspend")
                row("op_member.act.restrict") { model.editing = "restrict" }.accessibilityIdentifier("op_member.act.restrict")
                if model.editing == "restrict" {
                    DatePicker("op_member.act.restrict.until", selection: $model.until).padding()
                    Toggle("op_member.act.restrict.clear", isOn: $model.clearRestriction).padding()
                    action("op_member.act.restrict", copy: "txt.common.save", enabled: model.canSend) { await model.restrict() }
                }
                row("op_member.act.invite_policy") { model.editing = "invite_policy" }.accessibilityIdentifier("op_member.act.invite_policy")
                if model.editing == "invite_policy" {
                    Stepper("op_member.act.invite_policy.weekly_limit · \(model.weeklyLimit)", value: $model.weeklyLimit, in: 0...OperatorRules.inviteMaximum).padding()
                    Toggle("op_member.act.invite_policy.paused", isOn: $model.paused).padding()
                    action("op_member.act.invite_policy", copy: "txt.common.save", enabled: model.canSend) { await model.invitePolicy() }
                }
            }.clipShape(.rect(cornerRadius: 25))
        }
    }
    private var report: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                if let path = model.selected["evidence"]["path"].string, let image = model.images[path] { Image(uiImage: image).resizable().scaledToFill().frame(width: 110, height: 110).clipShape(.rect(cornerRadius: 25)) }
                VStack(alignment: .leading) {
                    Text(verbatim: model.selected["evidence"]["body"].string ?? "op_report.evidence")
                    if let point = model.selected["evidence"]["place"].coordinate { Map { Marker("", coordinate: point.mapCoordinate) }.frame(height: 110) }
                }
            }.padding(16).frame(maxWidth: .infinity, minHeight: 145, alignment: .topLeading).background(.white, in: .rect(cornerRadius: 25)).accessibilityIdentifier("op_report.evidence")
            HStack { title("op_report.reporter"); Text(verbatim: "@" + (model.selected["reporter"]["name"].string ?? "")) }.accessibilityIdentifier("op_report.reporter")
            HStack { title("op_report.target_person"); Text(verbatim: "@" + (model.selected["target_person"]["name"].string ?? "")) }.accessibilityIdentifier("op_report.target_person")
            field("op_report.act.reason", text: $model.reason, reason: true).accessibilityIdentifier("op_report.act.reason")
            VStack(spacing: 0) {
                row("op_report.act.delete_message") { Task { await model.report("op_message_delete") } }.disabled(model.selected["target_kind"].string != "message").accessibilityIdentifier("op_report.act.delete_message")
                row("op_report.act.delete_pin") { Task { await model.report("op_pin_delete") } }.disabled(model.selected["target_kind"].string != "pin").accessibilityIdentifier("op_report.act.delete_pin")
                row("op_report.act.hide_image") { Task { await model.report("op_image_hide") } }.disabled(model.selected["evidence"]["path"].string.flatMap { model.images[$0] } == nil).accessibilityIdentifier("op_report.act.hide_image")
                row("op_report.act.resolve_handled") { Task { await model.report("op_report_resolve", resolution: "handled") } }.accessibilityIdentifier("op_report.act.resolve_handled")
                row("op_report.act.resolve_no_action") { Task { await model.report("op_report_resolve", resolution: "no_action") } }.accessibilityIdentifier("op_report.act.resolve_no_action")
            }.disabled(!model.canSend).clipShape(.rect(cornerRadius: 25))
        }.font(ComponentStyle.rounded(14, .semibold))
    }
    private var invites: some View {
        VStack(spacing: 24) {
            field("op_invites.act.reason", text: $model.reason, reason: true).accessibilityIdentifier("op_invites.act.reason")
            ForEach(Array(model.rows.enumerated()), id: \.offset) { _, value in
                HStack(alignment: .top, spacing: 12) {
                    Image("operator-invite").resizable().frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: "@" + (value["issuer"]["name"].string ?? "") + " → @" + (value["recipient"]["name"].string ?? ""))
                        CopyText(SettingsPresentation.stateCopy(value["state"].string ?? "")).font(ComponentStyle.rounded(12)).foregroundStyle(.gray)
                        Text(verbatim: SettingsPresentation.date(value["created_at"])).font(ComponentStyle.rounded(12)).foregroundStyle(.gray)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Toggle("op_invites.list.row.act.disable", isOn: Binding(get: { value["state"].string != "revoked" }, set: { enabled in if !enabled { Task { await model.mutate("op_invite_disable", payload: ["id": value["id"]]) } } })).labelsHidden().disabled(!model.canSend || !SettingsPresentation.canRevoke(value)).accessibilityIdentifier("op_invites.list.row.act.disable")
                }.font(ComponentStyle.rounded(16, .semibold)).padding(16).background(.white, in: .rect(cornerRadius: 25)).accessibilityIdentifier("op_invites.list.row")
            }
        }
    }
    @ViewBuilder private var locationPreview: some View {
        if let point = model.place {
            Map { Marker("", coordinate: point.mapCoordinate) }.frame(height: 110).clipShape(.rect(cornerRadius: 25))
        }
    }
    private var stickers: some View {
        VStack(spacing: 12) {
            field("op_stickers.act.reason", text: $model.reason, reason: true).accessibilityIdentifier("op_stickers.act.reason")
            ForEach(Array(model.rows.enumerated()), id: \.offset) { _, value in
                VStack(alignment: .leading, spacing: 0) {
                    row(value["name"].string ?? "op_stickers.list.row") { model.open(.op_sticker, row: value) }
                    Text(verbatim: "op_stickers.list.row.status · " + (value["state"].string ?? "")).font(ComponentStyle.rounded(12)).foregroundStyle(.gray)
                    Toggle("op_stickers.list.row.act.select", isOn: Binding(get: { model.selectedIDs.contains(value["id"].string ?? "") }, set: { model.select(value, enabled: $0) })).font(ComponentStyle.rounded(14)).padding(16).disabled(!OperatorPresentation.selectable(value)).accessibilityIdentifier("op_stickers.list.row.act.select")
                }.background(.white, in: .rect(cornerRadius: 25)).accessibilityIdentifier("op_stickers.list.row")
            }
            if model.street != nil { Map(initialPosition: model.area.map { .camera(MapCamera(centerCoordinate: $0.reviewCoordinate.mapCoordinate, distance: 600, pitch: 50)) } ?? .automatic) {
                if let area = model.area { MapPolygon(coordinates: area.vertices.map(\.mapCoordinate)).foregroundStyle(.blue.opacity(0.25)) }
                if let preview = model.preview { MapPolygon(coordinates: preview["area"].list.compactMap(\.coordinate).map(\.mapCoordinate)).foregroundStyle(.green.opacity(0.35)) }
                ForEach(Array(model.rows.enumerated()), id: \.offset) { _, value in if let point = value["place"].coordinate { Marker(value["name"].string ?? "", coordinate: point.mapCoordinate) } }
            }.mapStyle(.standard(elevation: .realistic)).environment(\.colorScheme, .dark).frame(height: 170).clipShape(.rect(cornerRadius: 25)).accessibilityIdentifier("op_stickers.area_map") }
            action("op_stickers.act.create") { model.open(.op_sticker_new) }.accessibilityIdentifier("op_stickers.act.create")
            action("op_stickers.act.preview_area") { await model.previewArea() }.accessibilityIdentifier("op_stickers.act.preview_area")
            action("op_stickers.act.publish_area", green: true, enabled: model.canSend && model.previewIDs == model.selectedIDs) { model.askPublish() }.accessibilityIdentifier("op_stickers.act.publish_area")
        }
    }
    private var sticker: some View {
        VStack(spacing: 20) {
            field("op_sticker.act.reason", text: $model.reason, reason: true).accessibilityIdentifier("op_sticker.act.reason")
            VStack(spacing: 0) {
                row("op_sticker.act.write", copy: "txt.op.write_reason") { Task { await model.write() } }.disabled(model.busy || ["suspended", "replaced"].contains(model.state)).accessibilityIdentifier("op_sticker.act.write")
                row("op_sticker.act.installed") { Task { await model.mutate("op_sticker_step", payload: ["id": model.selected["id"], "step": .string("installed")]) } }.disabled(!model.canSend || !["verified_locked", "installed", "published"].contains(model.state)).accessibilityIdentifier("op_sticker.act.installed")
                row("op_sticker.act.move", copy: model.place == nil ? nil : "txt.common.save") { Task { if model.place == nil { await model.beginPlace() } else { await model.savePlace() } } }.disabled(["suspended", "replaced"].contains(model.state) || model.busy || (model.place != nil && !model.canSend)).accessibilityIdentifier("op_sticker.act.move")
                row("op_sticker.act.replace") { model.askSticker(true) }.disabled(!model.canSend || model.state == "replaced").accessibilityIdentifier("op_sticker.act.replace")
                row("op_sticker.act.suspend") { model.askSticker(false) }.disabled(!model.canSend || model.state == "replaced").accessibilityIdentifier("op_sticker.act.suspend")
            }.clipShape(.rect(cornerRadius: 25))
            locationPreview
            Text(verbatim: "op_sticker.st." + model.state).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.gray).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 52)
                .modifier(OptionalIdentifier(identifier: model.state == "registered" ? "op_sticker.st.registered" : nil))
                .modifier(OptionalIdentifier(identifier: model.state == "verified_locked" ? "op_sticker.st.verified_locked" : nil))
                .modifier(OptionalIdentifier(identifier: model.state == "installed" ? "op_sticker.st.installed" : nil))
                .modifier(OptionalIdentifier(identifier: model.state == "published" ? "op_sticker.st.published" : nil))
                .modifier(OptionalIdentifier(identifier: model.state == "suspended" ? "op_sticker.st.suspended" : nil))
                .modifier(OptionalIdentifier(identifier: model.state == "replaced" ? "op_sticker.st.replaced" : nil))
        }
    }
}

struct OperatorPlace: View {
    @Bindable var model: OperatorPresentation
    @State private var camera: MapCameraPosition = .automatic
    var body: some View {
        MapReader { proxy in
            ZStack(alignment: .topLeading) {
                PlacementMap(camera: $camera, area: model.area, proxy: proxy) {
                    if let point = model.candidate {
                        Annotation("", coordinate: point.mapCoordinate) {
                            Image("operator-invite").resizable().frame(width: 30, height: 30)
                                .gesture(DragGesture(coordinateSpace: .named("operator-place")).onChanged { value in if let point = proxy.convert(value.location, from: .local) { model.candidate = GeoCoordinate(latitude: point.latitude, longitude: point.longitude) } })
                        }
                    }
                }
                    .onTapGesture { location in if let point = proxy.convert(location, from: .local) { model.candidate = GeoCoordinate(latitude: point.latitude, longitude: point.longitude) } }
                Button { model.finishPlace(save: false) } label: { Image(systemName: "chevron.left").frame(width: 48, height: 48) }.buttonStyle(.glass).padding(.leading, 23).padding(.top, 62).accessibilityLabel(Copy("txt.common.back").text).accessibilityIdentifier("op_place.act.back")
                VStack {
                    Spacer()
                    Button { model.finishPlace(save: true) } label: { CopyText(Copy("txt.common.done")).frame(maxWidth: .infinity).frame(height: 40) }.buttonStyle(.glassProminent).tint(.green).disabled(model.candidate == nil).padding(.horizontal, 25).padding(.bottom, 102).accessibilityIdentifier("op_place.act.done")
                }
                VStack {
                    if model.load.stateKey == "st.loading" { ProgressView() }
                    if let message = model.message { Toast(copy: message, retry: { Task { await model.loadPlace() } }) }
                }.padding(.horizontal, 24).padding(.top, 125).accessibilityIdentifier(model.load.stateKey)
            }.coordinateSpace(name: "operator-place")
        }.onChange(of: model.placeCenter, initial: true) { _, center in if let center { camera = .camera(MapCamera(centerCoordinate: center.mapCoordinate, distance: 600, pitch: 50)) } }
            .ignoresSafeArea().preferredColorScheme(.dark).accessibilityIdentifier("op_place")
    }
}
