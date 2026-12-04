import SwiftUI
import MapKit

struct OperatorScreens: View {
    @Bindable var model: OperatorPresentation
    var body: some View {
        if model.allowed() {
            NavigationStack {
                content
                    .navigationTitle(model.title.text)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        if model.screen != .op_place {
                            ToolbarItem(placement: .topBarLeading) {
                                Button(Copy("txt.common.back").text, systemImage: "chevron.left", action: model.back)
                            }
                        }
                        if model.screen == .op_stickers {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button(Copy("txt.op.sticker_create").text, systemImage: "plus") { model.open(.op_sticker_new) }
                                    .accessibilityIdentifier("op_stickers.act.create")
                            }
                        }
                    }
                    .alert(model.confirmation?.copy.text ?? "", isPresented: Binding(get: { model.confirmation != nil }, set: { if !$0 { model.cancelConfirm() } }), presenting: model.confirmation) { request in
                        Button(request.action.text, role: request.destructive ? .destructive : nil) { Task { await model.confirm(request) } }
                        Button(Copy("txt.common.cancel").text, role: .cancel, action: model.cancelConfirm)
                    }
            }.task(id: model.screen) { await model.refresh() }
        }
    }
    @ViewBuilder private var status: some View {
        Section {
            if let message = model.message { Text(message.text) }
            if model.busy { ProgressView() }
            Group {
                switch model.load {
                case .loading: ProgressView()
                case .empty(let copy), .offlineEmpty(let copy): ContentUnavailableView(copy.text, systemImage: "tray")
                case .error(let copy):
                    ContentUnavailableView(copy.text, systemImage: "exclamationmark.triangle")
                    Button(Copy("txt.common.retry").text) { Task { await model.refresh() } }
                case .offline: Text(Copy("txt.common.offline_read").text)
                default: EmptyView()
                }
            }.accessibilityIdentifier(model.load.stateKey)
            if model.hasMore {
                Button { Task { await model.refresh(more: true) } } label: { Image(systemName: "chevron.down") }
                    .accessibilityLabel(Copy("txt.common.next").text)
            }
        }
    }
    @ViewBuilder private var content: some View {
        switch model.screen {
        case .op_home:
            List {
                Button { model.open(.op_members) } label: { HStack { Text(Copy("txt.op.home_members").text); Spacer(); Image(systemName: "chevron.right").foregroundStyle(.secondary) } }.accessibilityIdentifier("op_home.act.members")
                Button { model.open(.op_reports) } label: { HStack { Text(Copy("txt.op.home_reports").text); Spacer(); Image(systemName: "chevron.right").foregroundStyle(.secondary) } }.accessibilityIdentifier("op_home.act.reports")
                Button { model.open(.op_invites) } label: { HStack { Text(Copy("txt.op.home_invites").text); Spacer(); Image(systemName: "chevron.right").foregroundStyle(.secondary) } }.accessibilityIdentifier("op_home.act.invites")
                Button { model.open(.op_stickers) } label: { HStack { Text(Copy("txt.op.home_stickers").text); Spacer(); Image(systemName: "chevron.right").foregroundStyle(.secondary) } }.accessibilityIdentifier("op_home.act.stickers")
                Button { model.open(.op_policy) } label: { HStack { Text(Copy("txt.op.home_policy").text); Spacer(); Image(systemName: "chevron.right").foregroundStyle(.secondary) } }.accessibilityIdentifier("op_home.act.policy")
                Button { model.open(.op_filter) } label: { HStack { Text(Copy("txt.op.home_filter").text); Spacer(); Image(systemName: "chevron.right").foregroundStyle(.secondary) } }.accessibilityIdentifier("op_home.act.filter")
            }.accessibilityIdentifier("op_home")
        case .op_members:
            List {
                ForEach(Array(model.rows.enumerated()), id: \.offset) { _, row in
                    Button { model.open(.op_member, row: row) } label: {
                        VStack(alignment: .leading) {
                            Text(row["person"]["name"].string ?? "")
                            Text(OperatorPresentation.memberCopy(row["status"].string ?? "active").text).font(.caption).foregroundStyle(.secondary)
                            if row["restricted_until"].string != nil { Text(Copy("txt.op.member_restricted_until_format", OperatorPresentation.dateTime(row["restricted_until"])).text).font(.caption) }
                            Text(Copy("txt.op.member_invites_format", String(Int(row["weekly_limit"].number ?? 0))).text).font(.caption)
                            if row["invite_paused"].bool { Text(Copy("txt.op.member_invites_paused").text).font(.caption) }
                        }
                    }.accessibilityIdentifier("op_members.list.row")
                }
                status
            }.searchable(text: $model.query, prompt: Copy("txt.op.members_search").text)
                .onSubmit(of: .search) { Task { await model.search() } }
                .accessibilityIdentifier("op_members.act.search")
                .accessibilityIdentifier("op_members")
        case .op_member: member.accessibilityIdentifier("op_member")
        case .op_reports:
            List {
                Picker(Copy("txt.op.reports_title").text, selection: Binding(get: { model.reportState }, set: { state in Task { await model.changeFilter(state) } })) {
                    Text(Copy("txt.op.reports_open").text).tag("open")
                    Text(Copy("txt.op.reports_closed").text).tag("closed")
                }.pickerStyle(.segmented).accessibilityIdentifier("op_reports.act.filter")
                ForEach(Array(model.rows.enumerated()), id: \.offset) { _, row in
                    Button { model.open(.op_report, row: row) } label: {
                        VStack(alignment: .leading) {
                            Text(OperatorPresentation.kindCopy(row["target_kind"].string ?? "message").text)
                            Text(OperatorPresentation.reasonCopy(row["reason"].string ?? "other").text)
                            Text(OperatorPresentation.dateTime(row["created_at"])).font(.caption).foregroundStyle(.secondary)
                        }
                    }.accessibilityIdentifier("op_reports.list.row")
                }
                status
            }.accessibilityIdentifier("op_reports")
        case .op_report: report.accessibilityIdentifier("op_report")
        case .op_invites:
            List {
                ForEach(Array(model.rows.enumerated()), id: \.offset) { _, row in
                    VStack(alignment: .leading) {
                        Text((row["issuer"]["name"].string ?? "") + " → " + (row["recipient"]["name"].string ?? ""))
                        Text(OperatorPresentation.inviteCopy(row["state"].string ?? "usable").text).font(.caption)
                        Text(OperatorPresentation.dateTime(row["created_at"])).font(.caption).foregroundStyle(.secondary)
                    }.accessibilityIdentifier("op_invites.list.row")
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if model.canSend && SettingsPresentation.canRevoke(row) {
                                Button(Copy("txt.op.invite_disable").text, role: .destructive) { Task { await model.mutate("op_invite_disable", payload: ["id": row["id"]]) } }
                                    .accessibilityIdentifier("op_invites.list.row.act.disable")
                            }
                        }
                }
                status
            }.accessibilityIdentifier("op_invites")
        case .op_stickers: stickers.accessibilityIdentifier("op_stickers")
        case .op_sticker: sticker.accessibilityIdentifier("op_sticker")
        case .op_sticker_new:
            Form {
                TextField(Copy("txt.op.sticker_name").text, text: $model.name).accessibilityIdentifier("op_sticker_new.act.name")
                Button(Copy("txt.op.sticker_place").text) { Task { await model.beginPlace() } }.accessibilityIdentifier("op_sticker_new.act.place")
                if let point = model.place { Map { Marker("", coordinate: point.mapCoordinate) }.frame(height: 150) }
                if model.canSend && model.place != nil && !model.name.isEmpty && model.name.unicodeScalars.count <= OperatorRules.nameMaximum {
                    Button(Copy("txt.op.sticker_register").text) { Task { await model.savePlace() } }.accessibilityIdentifier("op_sticker_new.act.create")
                }
                status
            }.accessibilityIdentifier("op_sticker_new")
        case .op_place: OperatorPlace(model: model)
        case .op_filter:
            List {
                Section {
                    ForEach(model.words, id: \.self) { word in
                        Text(word).accessibilityIdentifier("op_filter.words.row")
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(Copy("txt.common.delete").text, role: .destructive) { model.words.removeAll { $0 == word } }.accessibilityIdentifier("op_filter.words.row.act.remove")
                            }
                    }
                }
                Section {
                    TextField(Copy("txt.op.filter_add").text, text: $model.word).onSubmit(model.addWord).accessibilityIdentifier("op_filter.act.add")
                    if model.canSend {
                        Button(Copy("txt.op.filter_save").text) { Task { await model.saveWords() } }.accessibilityIdentifier("op_filter.act.save")
                    }
                }
                status
            }.accessibilityIdentifier("op_filter")
        case .op_policy:
            Form {
                LabeledContent(Copy("txt.op.policy_current").text, value: model.load.value?["version"].string ?? "").accessibilityIdentifier("op_policy.current_version")
                TextField(Copy("txt.op.policy_new_version").text, text: $model.newVersion).accessibilityIdentifier("op_policy.act.new_version")
                if model.canSend && !model.newVersion.isEmpty && model.newVersion != model.load.value?["version"].string && model.newVersion.unicodeScalars.count <= OperatorRules.versionMaximum {
                    Button(Copy("txt.op.policy_raise").text, action: model.askPolicy).accessibilityIdentifier("op_policy.act.raise")
                }
                status
            }.accessibilityIdentifier("op_policy")
        }
    }
    private var member: some View {
        Form {
            Section {
                Text(model.selected["person"]["name"].string ?? "")
                if model.canSuspendMember {
                    Toggle(Copy(model.selected["status"].string == "suspended" ? "txt.op.unsuspend" : "txt.op.suspend").text,
                           isOn: Binding(get: { model.selected["status"].string == "suspended" }, set: { _ in model.askSuspend() })).accessibilityIdentifier("op_member.act.suspend")
                }
            }
            Section(Copy("txt.op.restrict").text) {
                Toggle(Copy("txt.op.unrestrict").text, isOn: $model.clearRestriction)
                if !model.clearRestriction { DatePicker(Copy("txt.op.restrict_until").text, selection: $model.until) }
                if model.canSend && (model.clearRestriction || model.until > Date()) {
                    Button(Copy("txt.common.save").text) { Task { await model.restrict() } }.accessibilityIdentifier("op_member.act.restrict")
                }
            }
            Section {
                Stepper(value: $model.weeklyLimit, in: 0...OperatorRules.inviteMaximum) { LabeledContent(Copy("txt.op.invite_limit").text, value: String(model.weeklyLimit)) }
                Toggle(Copy("txt.op.invite_pause").text, isOn: $model.paused)
                if model.canSend { Button(Copy("txt.common.save").text) { Task { await model.invitePolicy() } }.accessibilityIdentifier("op_member.act.invite_policy") }
            }
            status
        }
    }
    private var report: some View {
        List {
            Section(Copy("txt.op.report_evidence").text) {
                Text(model.selected["evidence"]["body"].string ?? "")
                if let path = model.selected["evidence"].storageImage("", bucket: model.selected["evidence"]["bucket"].string ?? ""), let image = model.images[path] { Image(uiImage: image).resizable().scaledToFit() }
                if let point = model.selected["evidence"]["place"].coordinate { Map { Marker("", coordinate: point.mapCoordinate) }.frame(height: 150) }
            }.accessibilityIdentifier("op_report.evidence")
            Section {
                LabeledContent(Copy("txt.op.report_reporter").text, value: model.selected["reporter"]["name"].string ?? "").accessibilityIdentifier("op_report.reporter")
                LabeledContent(Copy("txt.op.report_target").text, value: model.selected["target_person"]["name"].string ?? "").accessibilityIdentifier("op_report.target_person")
            }
            if model.canSend && model.selected["state"].string == "open" {
                Section {
                    if model.reportActions.contains("delete_message") { Button(Copy("txt.op.delete_message").text) { Task { await model.report("op_message_delete") } }.accessibilityIdentifier("op_report.act.delete_message") }
                    if model.reportActions.contains("delete_pin") { Button(Copy("txt.op.delete_pin").text) { Task { await model.report("op_pin_delete") } }.accessibilityIdentifier("op_report.act.delete_pin") }
                    if model.reportActions.contains("hide_image") { Button(Copy("txt.op.hide_image").text) { Task { await model.report("op_image_hide") } }.accessibilityIdentifier("op_report.act.hide_image") }
                    if model.reportActions.contains("resolve_handled") { Button(Copy("txt.op.resolve_handled").text) { Task { await model.report("op_report_resolve", resolution: "handled") } }.accessibilityIdentifier("op_report.act.resolve_handled") }
                    if model.reportActions.contains("resolve_no_action") { Button(Copy("txt.op.resolve_no_action").text) { Task { await model.report("op_report_resolve", resolution: "no_action") } }.accessibilityIdentifier("op_report.act.resolve_no_action") }
                }
            }
            status
        }
    }
    private var stickers: some View {
        List {
            Section {
                ForEach(Array(model.rows.enumerated()), id: \.offset) { _, row in
                    Button { model.open(.op_sticker, row: row) } label: {
                        VStack(alignment: .leading) {
                            Text(row["name"].string ?? "")
                            Text(OperatorPresentation.stickerCopy(row["state"].string ?? "registered").text).font(.caption).foregroundStyle(.secondary)
                        }
                    }.accessibilityIdentifier("op_stickers.list.row")
                }
            }
            Section {
                ForEach(Array(model.rows.filter(OperatorPresentation.selectable).enumerated()), id: \.offset) { _, row in
                    Toggle(row["name"].string ?? "", isOn: Binding(get: { model.selectedIDs.contains(row["id"].string ?? "") }, set: { model.select(row, enabled: $0) })).accessibilityIdentifier("op_stickers.list.row.act.select")
                }
                if model.street != nil {
                    Map {
                        if let area = model.area { MapPolygon(coordinates: area.vertices.map(\.mapCoordinate)).foregroundStyle(.blue.opacity(0.25)) }
                        if let preview = model.preview { MapPolygon(coordinates: preview["area"].list.compactMap(\.coordinate).map(\.mapCoordinate)).foregroundStyle(.green.opacity(0.35)) }
                    }.frame(height: 170).accessibilityIdentifier("op_stickers.area_map")
                    Label(Copy("txt.op.area_current").text, systemImage: "square.fill").foregroundStyle(.blue)
                    if model.preview != nil { Label(Copy("txt.op.area_next").text, systemImage: "square.fill").foregroundStyle(.green) }
                }
                if model.canPreviewArea {
                    Button(Copy("txt.op.area_preview").text) { Task { await model.previewArea() } }.accessibilityIdentifier("op_stickers.act.preview_area")
                }
                if model.canSend && model.preview != nil && model.previewIDs == model.selectedIDs {
                    Button(Copy("txt.op.area_publish").text, action: model.askPublish).accessibilityIdentifier("op_stickers.act.publish_area")
                }
            } header: { Text(Copy("txt.op.area_section").text) } footer: { Text(Copy("txt.op.area_select_note").text) }
            status
        }
    }
    private var sticker: some View {
        List {
            Section {
                Text(model.selected["name"].string ?? "")
                Text(OperatorPresentation.stickerCopy(model.state).text).font(.caption).foregroundStyle(.secondary)
                .modifier(OptionalIdentifier(identifier: model.state == "registered" ? "op_sticker.st.registered" : nil))
                .modifier(OptionalIdentifier(identifier: model.state == "verified_locked" ? "op_sticker.st.verified_locked" : nil))
                .modifier(OptionalIdentifier(identifier: model.state == "installed" ? "op_sticker.st.installed" : nil))
                .modifier(OptionalIdentifier(identifier: model.state == "published" ? "op_sticker.st.published" : nil))
                .modifier(OptionalIdentifier(identifier: model.state == "suspended" ? "op_sticker.st.suspended" : nil))
                .modifier(OptionalIdentifier(identifier: model.state == "replaced" ? "op_sticker.st.replaced" : nil))
                if let point = model.place ?? model.selected["place"].coordinate { Map { Marker("", coordinate: point.mapCoordinate) }.frame(height: 150) }
            }
            if model.canSend {
                Section {
                    if model.stickerActions.contains("write") { Button(Copy("txt.op.sticker_write").text) { Task { await model.write() } }.accessibilityIdentifier("op_sticker.act.write") }
                    if model.stickerActions.contains("installed") { Button(Copy("txt.op.sticker_installed").text) { Task { await model.mutate("op_sticker_step", payload: ["id": model.selected["id"], "step": .string("installed")]) } }.accessibilityIdentifier("op_sticker.act.installed") }
                }
                Section {
                    if model.stickerActions.contains("move") { Button(Copy(model.place == nil ? "txt.op.sticker_move" : "txt.common.save").text) { Task { if model.place == nil { await model.beginPlace() } else { await model.savePlace() } } }.accessibilityIdentifier("op_sticker.act.move") }
                    if model.stickerActions.contains("replace") { Button(Copy("txt.op.sticker_replace").text, role: .destructive) { model.askSticker(true) }.accessibilityIdentifier("op_sticker.act.replace") }
                    if model.stickerActions.contains("suspend") { Button(Copy("txt.op.sticker_suspend").text, role: .destructive) { model.askSticker(false) }.accessibilityIdentifier("op_sticker.act.suspend") }
                }
            }
            status
            if model.canSend {
                Section {
                    Button(Copy("txt.op.sticker_delete").text, role: .destructive, action: model.askStickerDelete)
                        .accessibilityIdentifier("op_sticker.act.delete")
                }
            }
        }
    }
}

struct OperatorPlace: View {
    @Bindable var model: OperatorPresentation
    @State private var camera: MapCameraPosition = .automatic
    var body: some View {
        MapReader { proxy in
            Map(position: $camera) {
                if let point = model.candidate { Marker("", coordinate: point.mapCoordinate) }
            }.onTapGesture { location in
                if let point = proxy.convert(location, from: .local) { model.candidate = GeoCoordinate(latitude: point.latitude, longitude: point.longitude) }
            }
        }.onChange(of: model.placeCenter, initial: true) { _, center in
            if let center { camera = .camera(MapCamera(centerCoordinate: center.mapCoordinate, distance: 600)) }
        }.toolbar {
            ToolbarItem(placement: .bottomBar) {
                Button(Copy("txt.common.back").text) { model.finishPlace(save: false) }.accessibilityIdentifier("op_place.act.back")
            }
            if model.candidate != nil {
                ToolbarItem(placement: .bottomBar) {
                    Button(Copy("txt.op.place_done").text) { model.finishPlace(save: true) }.accessibilityIdentifier("op_place.act.done")
                }
            }
        }.overlay(alignment: .top) {
            if let message = model.message {
                VStack { Text(message.text); Button(Copy("txt.common.retry").text) { Task { await model.loadPlace() } } }
            }
        }.accessibilityIdentifier("op_place")
    }
}
