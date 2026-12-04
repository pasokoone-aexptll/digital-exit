import SwiftUI
import MapKit

extension PinPresentation {
    func photo(_ person: JSONValue) -> Image {
        person["avatar_path"].string.flatMap { images[$0] }.map { Image(uiImage: $0) } ?? Image(uiImage: UIImage())
    }
    func chip(_ person: JSONValue, mine: Bool = false, nameOnly: Bool = false, light: Bool = false) -> some View {
        PersonChip(photo: photo(person), name: person["name"].string ?? "", withdrawn: person["withdrawn"].bool, isSelf: mine, nameOnly: nameOnly, nameColor: light ? .gray : ComponentStyle.meta, onSelect: {}, person: person)
    }
}

struct HomeScreen: View {
    @Bindable var model: PinPresentation
    var ghost: GhostAppearance = .public
    var selectGhost: (Bool) -> Void = { _ in }
    var create: () -> Void
    var open: (PinRecord) -> Void
    var invite: () -> Void = {}
    var bottomBar: AnyView
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image("home-logo").resizable().scaledToFit().frame(width: 94, height: 39).accessibilityIdentifier("home.logo")
                    GhostToggle(state: ghost, currentGhost: ghost == .ghost, onSelect: selectGhost, light: true).accessibilityIdentifier("home.ghost_toggle")
                    Spacer()
                    Button(action: create) { Image("home-plus").resizable().frame(width: 49, height: 49) }
                        .accessibilityLabel(Copy("txt.pin.create_title").text).accessibilityIdentifier("home.act.create_pin")
                }.padding(.horizontal, 20).padding(.top, max(geometry.safeAreaInsets.top, 53))
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if case .loading = model.homeLoad { ProgressView().frame(maxWidth: .infinity) }
                        ForEach(HomeSection.allCases, id: \.self) { section in
                            let rows = model.rows(section)
                            if rows.isEmpty {
                                Color.clear.frame(height: 0).accessibilityIdentifier(section.emptyIdentifier)
                            } else {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        Image(section == .plain ? "home-section-plain" : "home-section").resizable().scaledToFit().frame(width: 22, height: 22)
                                        CopyText(section.copy).font(ComponentStyle.rounded(14, .semibold))
                                    }.foregroundStyle(section == .plain ? Color.gray : Color.green).padding(.horizontal, 14).frame(height: 37)
                                        .background(.white, in: .capsule).padding(.vertical, 4).accessibilityIdentifier(section.identifier)
                                    ForEach(rows) { pin in HomePinRow(model: model, pin: pin, open: { open(pin) }) }
                                }
                            }
                        }
                        if model.pins.isEmpty, model.homeLoad.stateKey != "st.loading", model.homeLoad.stateKey != "st.error" {
                            CopyText(Copy("txt.home.empty")).frame(maxWidth: .infinity, minHeight: 120).accessibilityIdentifier("home.st.empty")
                        }
                    }.padding(.horizontal, 20).padding(.top, 43).padding(.bottom, 16)
                }.refreshable { await model.refreshHome() }.accessibilityIdentifier("home.act.refresh")
                if let remaining = model.remaining {
                    Button(action: invite) {
                        HStack(spacing: 0) {
                            HStack(spacing: 12) {
                                Image("home-invite").resizable().frame(width: 56, height: 56)
                                VStack(alignment: .leading, spacing: 3) {
                                    CopyText(Copy("txt.home.invite_banner")).font(ComponentStyle.rounded(13.7, .semibold)).accessibilityIdentifier("home.invite_banner")
                                    CopyText(Copy("txt.home.invite_remaining", String(remaining))).font(ComponentStyle.rounded(11.7)).padding(.horizontal, 9).padding(.vertical, 5)
                                        .background(Color(red: 241/255, green: 52/255, blue: 80/255), in: .capsule).accessibilityIdentifier("home.invite_banner.remaining")
                                }
                                Spacer(minLength: 0)
                            }.padding(9).background(Color(red: 1, green: 94/255, blue: 117/255))
                            Image("home-ticket").resizable().frame(width: 2, height: 73)
                            Color(red: 1, green: 94/255, blue: 117/255).opacity(0.65).frame(width: 70)
                        }.frame(height: 73).clipShape(.rect(cornerRadius: 16)).foregroundStyle(.white)
                    }.buttonStyle(.plain).accessibilityIdentifier("home.invite_banner.act.open").padding(.horizontal, 16).padding(.bottom, 15)
                }
                bottomBar
            }.background(alignment: .bottomTrailing) { Image("home-cloud").resizable().scaledToFit().frame(width: 300).offset(x: 65, y: -190) }
                .background(Color(white: 0.95)).overlay(alignment: .top) {
                    if let notice = model.homeNotice {
                        Toast(copy: notice, retry: { Task { await model.refreshHome() } }, light: true).padding(.top, 105).padding(.horizontal, 16)
                            .modifier(OptionalIdentifier(identifier: model.homeLoad.stateKey == "st.error" ? "home.st.error" : nil))
                    }
                }.accessibilityIdentifier(model.homeLoad.stateKey).accessibilityIdentifier("home")
        }.ignoresSafeArea().preferredColorScheme(.light)
    }
}
struct HomePinRow: View {
    let model: PinPresentation
    let pin: PinRecord
    let open: () -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            model.photo(pin.host).resizable().scaledToFill().frame(width: 58, height: 58).clipShape(.rect(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    // 行の人物も共通 PersonChip の自己判定と読み上げを使用する。
                    model.chip(pin.host, mine: pin.mine, nameOnly: true, light: true).accessibilityIdentifier("home.pins.row.host")
                    if pin.recruiting { Text(verbatim: pin.counts).font(ComponentStyle.rounded(15)).foregroundStyle(.gray).accessibilityIdentifier("home.pins.row.counts") }
                }
                Button(action: open) { Text(verbatim: pin.body).font(ComponentStyle.rounded(17.2, .medium)).foregroundStyle(.black).frame(maxWidth: .infinity, alignment: .leading).lineLimit(2).accessibilityIdentifier("home.pins.row.body") }
                    .accessibilityIdentifier("home.pins.row.act.open")
                Button(action: open) {
                    HStack(spacing: 4) { Image("home-locate").resizable().frame(width: 9, height: 9); CopyText(Copy("txt.home.locate")) }
                        .font(ComponentStyle.rounded(9.7)).foregroundStyle(.gray)
                }.accessibilityIdentifier("home.pins.row.act.locate")
                if pin.section == .joined { CopyText(Copy(pin.state == "planned" ? "txt.pin.state_planned" : "txt.pin.state_arrived")).font(ComponentStyle.rounded(11)).foregroundStyle(.green).accessibilityIdentifier("home.pins.row.my_state") }
            }
        }.overlay(alignment: .trailing) { if pin.recruiting { AvatarStack(photos: pin.arrived.map(model.photo), total: pin.arrivedCount, light: true).accessibilityIdentifier("home.pins.row.arrived").allowsHitTesting(false) } }
            .buttonStyle(.plain).contentShape(.rect).onTapGesture(perform: open).padding(.bottom, 7)
    }
}

struct PinOverlay: View {
    @Bindable var model: PinPresentation
    var currentLocation: GeoCoordinate?
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if model.surface == .detail || model.surface == .edit {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        Group {
                            if model.surface == .detail { PinDetail(model: model) }
                            else { PinEditor(model: model, currentLocation: currentLocation) }
                        }.frame(height: model.expanded ? geometry.size.height - (model.surface == .edit ? 200 : 80) : model.counter != nil ? geometry.size.height - 276 : 386)
                            .background(.ultraThinMaterial, in: .rect(cornerRadius: 47))
                            .glassEffect(.clear, in: .rect(cornerRadius: 47)).padding(.horizontal, 6).padding(.bottom, 6)
                    }
                }
                if model.surface == .place { PinPlace(model: model) }
                if model.surface == .edit {
                    VStack {
                    if let notice = model.notice {
                        Toast(copy: notice)
                            .modifier(OptionalIdentifier(identifier: model.area == nil ? "pin_edit.st.area_unpublished" : nil))
                            .modifier(OptionalIdentifier(identifier: model.errorWord == "posting_restricted" ? "pin_edit.st.restricted" : nil))
                            .modifier(OptionalIdentifier(identifier: model.errorWord == "offline" ? "pin_edit.st.offline" : nil))
                            .modifier(OptionalIdentifier(identifier: model.errorWord == "daily_limit" ? "pin_edit.st.daily_limit" : nil))
                            .modifier(OptionalIdentifier(identifier: model.errorWord == "active_limit" ? "pin_edit.st.active_limit" : nil))
                            .modifier(OptionalIdentifier(identifier: model.errorWord == "recruit_limit" ? "pin_edit.st.recruit_limit" : nil))
                            .modifier(OptionalIdentifier(identifier: model.errorWord == "version_conflict" ? "pin_edit.st.version_conflict" : nil))
                            .modifier(OptionalIdentifier(identifier: model.errorWord == "invalid_input" ? "pin_edit.st.invalid" : nil))
                    }
                        if model.working { Toast(copy: Copy("txt.common.saving")) }
                        Spacer()
                    }.padding(.top, 120).padding(.horizontal, 15)
                }
                if model.joined { PinJoined(model: model) }
                if model.deleteVisible || model.blockTarget != nil {
                    Color.black.opacity(0.35)
                    ConfirmDialog(title: Copy(model.deleteVisible ? "txt.pin.delete_confirm" : "txt.block.confirm"),
                                  detail: nil,
                                  yes: Copy(model.deleteVisible ? "txt.pin.delete" : "txt.block.block"), destructive: true, stacked: !model.deleteVisible,
                                  onConfirm: { Task { if model.deleteVisible { await model.confirmDelete() } else { await model.confirmBlock() } } },
                                  onCancel: { if model.deleteVisible { model.cancelDelete() } else { model.cancelBlock() } })
                }
            }
        }.preferredColorScheme(.dark)
    }
}
struct PinHandle: View {
    @Binding var expanded: Bool
    let identifier: String
    var body: some View {
        Capsule().fill(.white.opacity(0.4)).frame(width: 36, height: 5).frame(maxWidth: .infinity).frame(height: 14).contentShape(.rect)
            .gesture(DragGesture().onEnded { value in withAnimation { expanded = value.translation.height < 0 } })
            .accessibilityIdentifier(identifier)
    }
}
struct PinClose: View {
    let identifier: String
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image("pin-close").resizable().scaledToFit().frame(width: 22, height: 22).rotationEffect(.degrees(-45)).frame(width: 42, height: 42).glassEffect(.regular, in: .circle) }
            .buttonStyle(.plain).accessibilityLabel(Copy("txt.common.close").text).accessibilityIdentifier(identifier)
    }
}
struct PinDetail: View {
    @Environment(\.safety) private var safety
    @Bindable var model: PinPresentation
    var body: some View {
        VStack(spacing: 0) {
            PinHandle(expanded: $model.expanded, identifier: "pin.act.expand")
            HStack {
                Image("pin-logo").resizable().scaledToFit().frame(width: 70, height: 28)
                Spacer()
                if model.selected?.mine == false {
                    Menu {
                        Button { if let pin = model.selected { safety?.openReport(.pin(pin)) } } label: { CopyText(Copy("txt.report.report")) }
                        Button(action: model.requestBlock) { CopyText(Copy("txt.block.block")) }
                    } label: { Image("pin-more").resizable().scaledToFit().frame(width: 42, height: 42) }
                        .accessibilityIdentifier("pin.act.more")
                }
                PinClose(identifier: "pin.act.close", action: model.close)
            }.padding(.horizontal, 22)
            ScrollView {
                if let notice = model.notice {
                    Toast(copy: notice, retry: { Task { await model.refreshDetail() } }, light: true)
                        .modifier(OptionalIdentifier(identifier: model.errorWord == "not_found" ? "pin.st.gone" : "pin.st.error"))
                }
                if case .loading = model.detailLoad { ProgressView() }
                if let pin = model.selected, model.errorWord != "not_found" {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 18) {
                            model.photo(pin.host).resizable().scaledToFill().frame(width: 62, height: 62).clipShape(.rect(cornerRadius: 11))
                            if pin.recruiting { PinBadge().accessibilityIdentifier("pin.recruiting_badge") }
                            Spacer()
                        }
                        Text(verbatim: pin.body).font(ComponentStyle.rounded(20, .semibold)).accessibilityIdentifier("pin.body")
                        HStack(spacing: 8) {
                            model.chip(pin.host, mine: pin.mine, nameOnly: true).accessibilityIdentifier("pin.host")
                            Text(verbatim: pin.counts).accessibilityIdentifier("pin.counts")
                            CopyText(Copy("txt.pin.remaining_format", PinText.remaining(pin.expires.timeIntervalSince(model.now)))).font(ComponentStyle.rounded(11)).accessibilityIdentifier("pin.expires")
                            Spacer(minLength: 0)
                            AvatarStack(photos: pin.arrived.map(model.photo), total: pin.arrivedCount)
                        }.font(ComponentStyle.rounded(12)).foregroundStyle(ComponentStyle.meta)
                        if pin.mine {
                            Toggle(isOn: Binding(get: { pin.recruiting }, set: { value in Task { await model.setRecruiting(value) } })) {
                                Label { CopyText(Copy("txt.pin.recruit_label")) } icon: { Image("pin-recruit-switch").resizable().frame(width: 20, height: 20) }
                            }.disabled(model.working).tint(.green).accessibilityIdentifier("pin.act.recruit_switch")
                        }
                        if model.expanded {
                            VStack(alignment: .leading, spacing: 12) {
                                CopyText(Copy("txt.pin.arrived_heading")).font(ComponentStyle.rounded(13, .semibold))
                                HStack { model.chip(pin.host, mine: pin.mine); CopyText(Copy("txt.pin.host_mark")) }
                                ForEach(Array(pin.arrived.enumerated()), id: \.offset) { _, person in model.chip(person) }
                            }.accessibilityIdentifier("pin.arrived_list")
                            VStack(alignment: .leading, spacing: 12) {
                                CopyText(Copy("txt.pin.planned_heading")).font(ComponentStyle.rounded(13, .semibold))
                                ForEach(Array(pin.planned.enumerated()), id: \.offset) { _, person in model.chip(person) }
                            }.accessibilityIdentifier("pin.planned_list")
                        }
                    }.padding(.top, 18)
                }
            }.padding(.horizontal, 22)
            HStack {
                Spacer()
                if model.main == .arrive {
                    Button { Task { await model.attend("cancel") } } label: { CopyText(Copy("txt.pin.cancel")) }.accessibilityIdentifier("pin.act.cancel")
                }
                PinMainButton(model: model).accessibilityIdentifier("pin.act.main")
            }.padding(22)
        }.modifier(OptionalIdentifier(identifier: model.expanded ? "pin.st.expanded" : nil))
            .accessibilityIdentifier(model.detailLoad.stateKey).accessibilityIdentifier("pin")
    }
}
struct PinMainButton: View {
    @Bindable var model: PinPresentation
    var body: some View {
        Group {
            if model.main == .working { HStack { ProgressView(); CopyText(model.main.copy) }.font(ComponentStyle.rounded(16, .semibold)).frame(width: 164, height: 48).glassEffect(.regular, in: .capsule) }
            else if model.main == .none || model.errorWord == "not_found" { Color.clear.frame(width: 0, height: 0) }
            else {
                Button { Task { if model.main == .edit { await model.beginEdit() } else { await model.attend(model.main.rawValue) } } } label: {
                    if model.main == .edit { Image("pin-edit-icon").resizable().scaledToFit().frame(width: 23, height: 23).frame(width: 49, height: 48) }
                    else { HStack { if model.main == .arrive { Image("pin-check").resizable().frame(width: 18, height: 14) }; CopyText(model.main.copy) }.font(ComponentStyle.rounded(16, .semibold)).padding(.horizontal, 22).frame(height: 48) }
                }.buttonStyle(.plain).glassEffect(.regular.tint(model.main == .arrive ? .green : model.main == .leave ? .red : model.main == .join ? .black : .clear), in: .capsule).disabled(model.main == .full)
                    .accessibilityLabel(model.main.copy.text)
            }
        }.accessibilityIdentifier(model.main.identifier)
    }
}
struct PinBadge: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) { Image("pin-badge").resizable().frame(width: 22, height: 22); CopyText(Copy("txt.pin.recruiting")) }
                .font(ComponentStyle.rounded(16, .semibold)).foregroundStyle(Color(red: 52/255, green: 199/255, blue: 89/255)).padding(.horizontal, 14).frame(height: 37).background(.white, in: .capsule)
            Image("pin-tail").resizable().frame(width: 15, height: 10).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 5)
        }.fixedSize()
    }
}
struct PinJoined: View {
    @Bindable var model: PinPresentation
    var body: some View {
        VStack(spacing: 0) {
            HStack { Image("pin-logo").resizable().scaledToFit().frame(width: 70, height: 28); Spacer(); PinClose(identifier: "pin_joined.act.close") { model.joined = false } }.padding(.top, 86)
            if let pin = model.selected {
                model.photo(pin.host).resizable().scaledToFill().frame(width: 94, height: 94).clipShape(.rect(cornerRadius: 18))
                    .overlay(alignment: .topTrailing) { PinBadge().scaleEffect(0.8).offset(x: 50, y: -22) }.padding(.top, 75).accessibilityIdentifier("pin_joined.host_avatar")
            }
            Spacer().frame(height: model.joinedUnknown ? 72 : 118)
            if !model.joinedUnknown {
                Image("pin-joined-check").resizable().scaledToFit().frame(width: 58, height: 58).accessibilityIdentifier("pin_joined.check")
                CopyText(Copy("txt.pin.joined_title")).font(ComponentStyle.rounded(20, .semibold)).padding(.top, 25).accessibilityIdentifier("pin_joined.title")
            }
            CopyText(Copy(model.joinedUnknown ? "txt.pin.joined_unknown" : "txt.pin.joined_message")).font(ComponentStyle.rounded(13, .semibold)).multilineTextAlignment(.center).lineSpacing(8).padding(.top, 30)
                .modifier(OptionalIdentifier(identifier: model.joinedUnknown ? "pin_joined.st.unknown" : nil)).accessibilityIdentifier("pin_joined.message")
            Spacer()
        }.padding(.horizontal, 30).foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.ultraThinMaterial).accessibilityIdentifier("pin_joined")
    }
}

struct PinEditor: View {
    @Bindable var model: PinPresentation
    var currentLocation: GeoCoordinate?
    var body: some View {
        VStack(spacing: 0) {
            PinHandle(expanded: $model.expanded, identifier: "pin_edit.act.expand")
            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    Image("pin-logo").resizable().scaledToFit().frame(width: 62, height: 24)
                    Text(verbatim: String(Copy(model.draft.original == nil ? "txt.pin.create_title" : "txt.pin.edit_title").text.dropFirst(2)))
                }.font(ComponentStyle.rounded(17.6)).accessibilityIdentifier("pin_edit.title")
                Spacer(minLength: 0)
                PinClose(identifier: "pin_edit.act.close", action: model.close).disabled(model.working)
                Button { Task { await model.save() } } label: { Image("pin-check").resizable().scaledToFit().frame(width: 18, height: 14).frame(width: 42, height: 42) }
                    .buttonStyle(.plain).glassEffect(.regular.tint(.green), in: .circle).disabled(model.working || model.area == nil)
                    .accessibilityLabel(Copy(model.draft.original == nil ? "txt.pin.create" : "txt.common.save").text).accessibilityIdentifier("pin_edit.act.save")
            }.padding(.horizontal, 22)
            ScrollView {
                VStack(spacing: 18) {
                    if model.working { ProgressView().accessibilityIdentifier("pin_edit.st.saving") }
                    TextField(Copy("txt.pin.body_placeholder").text, text: $model.draft.body, axis: .vertical).font(ComponentStyle.rounded(18.6)).padding(.horizontal, 17).frame(minHeight: 50)
                        .background(.white.opacity(0.13), in: .rect(cornerRadius: 25)).accessibilityIdentifier("pin_edit.act.body")
                    VStack(spacing: 0) {
                        toggle("txt.pin.recruit_label", asset: "pin-recruit-switch", value: $model.draft.recruiting).accessibilityIdentifier("pin_edit.act.recruit_switch")
                        if model.draft.recruiting {
                            toggle("txt.pin.capacity_label", asset: "pin-capacity", value: Binding(get: { model.draft.capacityEnabled }, set: { model.draft.capacityEnabled = $0; if $0 { model.draft.capacity = PinRules.capacityInitial } })).accessibilityIdentifier("pin_edit.act.capacity_switch")
                            if model.draft.capacityEnabled {
                                if model.counter == "capacity" {
                                    HStack(spacing: 15) {
                                        Button { model.stepCapacity(-1) } label: { Image(systemName: "minus").frame(width: 42, height: 42).background(.white.opacity(0.3), in: .circle) }.accessibilityIdentifier("pin_edit.act.capacity_minus")
                                        Button { withAnimation { model.counter = nil } } label: { Text(verbatim: String(model.draft.capacity)).accessibilityIdentifier("pin_edit.capacity_value").frame(width: 147, height: 59).background(.black.opacity(0.13), in: .capsule) }.accessibilityIdentifier("pin_edit.act.capacity_expand")
                                        Button { model.stepCapacity(1) } label: { Image(systemName: "plus").frame(width: 42, height: 42).background(.white.opacity(0.3), in: .circle) }.accessibilityIdentifier("pin_edit.act.capacity_plus")
                                    }.font(ComponentStyle.rounded(30, .semibold)).padding(.vertical, 10).accessibilityIdentifier("pin_edit.st.expanded")
                                } else {
                                    HStack {
                                        CopyText(Copy("txt.pin.number_label")).font(ComponentStyle.rounded(16.619, .medium)).foregroundStyle(.white.opacity(0.77))
                                        Spacer(minLength: 8)
                                        Button { withAnimation { model.counter = "capacity" } } label: {
                                            HStack { Text(verbatim: String(model.draft.capacity)).accessibilityIdentifier("pin_edit.capacity_value"); Image("pin-counter").resizable().scaledToFit().frame(width: 12, height: 12).rotationEffect(.degrees(-45)) }
                                                .font(ComponentStyle.rounded(20.5)).frame(width: 103, height: 32).background(.black.opacity(0.13), in: .capsule)
                                        }.accessibilityIdentifier("pin_edit.act.capacity_expand")
                                    }.padding(.leading, 45).padding(.trailing, 12).frame(height: 48)
                                }
                            }
                        }
                        if model.draft.original == nil {
                            toggle("txt.pin.duration_label", asset: "pin-recruit-switch", value: Binding(get: { model.draft.durationEnabled }, set: { model.draft.durationEnabled = $0; if $0 { model.draft.durationIndex = 0 } })).accessibilityIdentifier("pin_edit.act.duration_switch")
                            if model.draft.durationEnabled {
                                if model.counter == "duration" {
                                    HStack(spacing: 15) {
                                        Button { model.stepDuration(-1) } label: { Image(systemName: "minus").frame(width: 42, height: 42).background(.white.opacity(0.3), in: .circle) }.accessibilityIdentifier("pin_edit.act.duration_minus")
                                        Button { withAnimation { model.counter = nil } } label: { CopyText(Copy(PinRules.durationKeys[model.draft.durationIndex])).accessibilityIdentifier("pin_edit.duration_value").frame(width: 147, height: 59).background(.black.opacity(0.13), in: .capsule) }.accessibilityIdentifier("pin_edit.act.duration_expand")
                                        Button { model.stepDuration(1) } label: { Image(systemName: "plus").frame(width: 42, height: 42).background(.white.opacity(0.3), in: .circle) }.accessibilityIdentifier("pin_edit.act.duration_plus")
                                    }.font(ComponentStyle.rounded(30, .semibold)).padding(.vertical, 10).accessibilityIdentifier("pin_edit.st.expanded")
                                } else {
                                    HStack {
                                        CopyText(Copy("txt.pin.number_label")).font(ComponentStyle.rounded(16.619, .medium)).foregroundStyle(.white.opacity(0.77))
                                        Spacer(minLength: 8)
                                        Button { withAnimation { model.counter = "duration" } } label: {
                                            HStack { CopyText(Copy(PinRules.durationKeys[model.draft.durationIndex])).accessibilityIdentifier("pin_edit.duration_value"); Image("pin-counter").resizable().scaledToFit().frame(width: 12, height: 12).rotationEffect(.degrees(-45)) }
                                                .font(ComponentStyle.rounded(20.5)).frame(width: 103, height: 32).background(.black.opacity(0.13), in: .capsule)
                                        }.accessibilityIdentifier("pin_edit.act.duration_expand")
                                    }.padding(.leading, 45).padding(.trailing, 12).frame(height: 48)
                                }
                            }
                        }
                    }.background(.white.opacity(0.13), in: .rect(cornerRadius: 25))
                    Button { model.beginPlace(current: currentLocation) } label: {
                        HStack(spacing: 12) { Image("pin-place-icon").resizable().scaledToFit().frame(width: 19, height: 22); CopyText(Copy(model.draft.place == nil ? "txt.pin.insert_map" : "txt.pin.change_map")); Spacer() }.padding(.horizontal, 16).frame(height: 50)
                    }.background(.white.opacity(0.13), in: .rect(cornerRadius: 25)).disabled(model.area == nil).accessibilityIdentifier("pin_edit.act.place")
                    if model.draft.original != nil {
                        CopyText(Copy("txt.pin.duration_fixed")).font(ComponentStyle.rounded(12)).accessibilityIdentifier("pin_edit.duration_fixed")
                        Button { model.deleteVisible = true } label: { CopyText(Copy("txt.pin.delete")) }.foregroundStyle(.red).accessibilityIdentifier("pin_edit.act.delete")
                    }
                    CopyText(Copy("txt.pin.limits_note", String(PinRules.daily), String(PinRules.active))).font(ComponentStyle.rounded(10)).frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("pin_edit.limits_note")
                }.disabled(model.working).padding(.horizontal, 22).padding(.top, 30).padding(.bottom, 30)
            }.scrollDismissesKeyboard(.interactively)
        }.buttonStyle(.plain).foregroundStyle(.white.opacity(0.77)).accessibilityIdentifier("pin_edit")
    }
    private func toggle(_ key: String, asset: String, value: Binding<Bool>) -> some View {
        Toggle(isOn: value) { HStack(spacing: 9) { Image(asset).resizable().scaledToFit().frame(width: 20, height: 20); CopyText(Copy(key)).font(ComponentStyle.rounded(16.6)) } }
            .tint(.green).padding(.horizontal, 16).frame(height: 49)
    }
}

struct PinPlace: View {
    @Bindable var model: PinPresentation
    @State private var camera: MapCameraPosition = .automatic
    @State private var dragging = false
    @State private var landed = true
#if DEBUG
    var sampleDragging = false
#endif
    private var isDragging: Bool {
#if DEBUG
        dragging || sampleDragging
#else
        dragging
#endif
    }
    var body: some View {
        MapReader { proxy in
            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    PlacementMap(camera: $camera, area: model.area, proxy: proxy) {
                        ForEach(Array((model.street?["stickers"].list ?? []).enumerated()), id: \.offset) { _, sticker in
                            if let point = sticker.coordinate { Annotation("", coordinate: point.mapCoordinate, anchor: .bottom) { Image("map-sticker").resizable().frame(width: 28, height: 38) } }
                        }
                        if let candidate = model.candidate {
                            Annotation("", coordinate: candidate.mapCoordinate, anchor: .center) {
                                PinPlacementRing(landed: landed).offset(y: 22).allowsHitTesting(false)
                            }
                            Annotation("", coordinate: candidate.mapCoordinate, anchor: .bottom) {
                                PinMarker(recruiting: model.draft.recruiting, photo: model.photo(model.draftHost), host: model.draftHost["name"].string ?? "", bodyText: model.draft.body,
                                          arrived: [], count: 0, capacity: model.draft.capacityEnabled ? model.draft.capacity : nil, onSelect: {})
                                    .scaleEffect(isDragging ? 0.943 : 0.82, anchor: .bottom).opacity(isDragging ? 0.7 : 1).offset(y: landed ? 0 : -150)

                                    .gesture(DragGesture(coordinateSpace: .named("pin-place-map")).onChanged { value in
                                        dragging = true
                                        if let coordinate = proxy.convert(value.location, from: .local) { model.candidate = .init(latitude: coordinate.latitude, longitude: coordinate.longitude) }
                                    }.onEnded { _ in withAnimation(.spring()) { dragging = false } })
                            }
                        }
                    }
                        .onTapGesture { location in
                            if let coordinate = proxy.convert(location, from: .local) {
                                landed = false; model.candidate = .init(latitude: coordinate.latitude, longitude: coordinate.longitude)
                                Task { @MainActor in
                                    await Task.yield()
                                    withAnimation(.spring()) { landed = true }
                                }
                            }
                        }.accessibilityIdentifier("pin_place.map")
                    Button { model.backFromPlace() } label: { Image(systemName: "chevron.left").font(.system(size: 22)).foregroundStyle(.white).frame(width: 42, height: 42).glassEffect(.regular, in: .circle) }
                        .accessibilityLabel(Copy("txt.common.back").text).accessibilityIdentifier("pin_place.act.back").padding(.leading, 24).padding(.top, 70)
                    if model.outside { Toast(copy: Copy("txt.pin.place_outside")).padding(.horizontal, 24).padding(.top, 125).accessibilityIdentifier("pin_place.st.outside") }
                    VStack(alignment: .leading, spacing: 12) {
                        CopyText(Copy("txt.pin.place_guide")).font(ComponentStyle.rounded(13, .semibold)).foregroundStyle(ComponentStyle.meta).accessibilityIdentifier("pin_place.guide")
                        Button(action: model.finishPlace) { HStack { Image("pin-check").resizable().frame(width: 18, height: 14); CopyText(Copy("txt.common.done")) }.font(ComponentStyle.rounded(17, .semibold)).frame(maxWidth: .infinity).frame(height: 48) }
                            .buttonStyle(.plain).background(Color.green, in: .capsule).disabled(!model.canPlace).opacity(model.canPlace ? 1 : 0.4).accessibilityIdentifier("pin_place.act.done")
                    }.padding(.horizontal, 24).padding(.bottom, 26).padding(.top, 62).background(LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)).frame(maxHeight: .infinity, alignment: .bottom)
                }.coordinateSpace(name: "pin-place-map").onAppear {
                    if let center = model.placeCenter { camera = .camera(MapCamera(centerCoordinate: center.mapCoordinate, distance: 600, pitch: 50)) }
                }
            }
        }.accessibilityIdentifier("pin_place")
    }
}

private struct PinPlacementRing: View {
    let landed: Bool
    @State private var rotating = false
    var body: some View {
        Image("pin-place-ring").resizable().frame(width: 62, height: 62)
            .rotationEffect(.degrees(rotating ? 360 : 0))
            .scaleEffect(x: landed ? 1 : 2, y: landed ? 22.0/62.0 : 44.0/62.0).opacity(landed ? 1 : 0)
            .onAppear { withAnimation(.linear(duration: 3).repeatForever(autoreverses: false)) { rotating = true } }
    }
}

extension PinText {
    static func remaining(_ interval: TimeInterval) -> String {
        let minutes = max(0, Int(interval / 60))
        let formats = Copy("txt.format.remaining", String(minutes / 60), String(minutes % 60), String(minutes)).text.components(separatedBy: "\u{3002}")
        let index = minutes >= 60 ? 0 : minutes >= 1 ? 1 : 2
        return formats[index].components(separatedBy: "\u{ff1a}").last ?? ""
    }
}

// PINと運営の場所選択で、同じMapKitと街の境界描画を使う。
struct PlacementMap<Markers: MapContent>: View {
    @Binding var camera: MapCameraPosition
    let area: StreetArea?
    let proxy: MapProxy
    @MapContentBuilder let markers: () -> Markers
    @State private var boundary: [CLLocationCoordinate2D] = []
    @State private var highlight: [CLLocationCoordinate2D] = []
    var body: some View {
        Map(position: $camera) {
            if let area {
                MapPolygon(coordinates: area.vertices.map(\.mapCoordinate)).foregroundStyle(.clear)
                MapPolyline(coordinates: boundary).stroke(Color(white: StreetBoundaryStyle.outerGray).opacity(StreetBoundaryStyle.outerOpacity), style: StrokeStyle(lineWidth: StreetBoundaryStyle.outerWidth, lineCap: .round, lineJoin: .round))
                MapPolyline(coordinates: highlight).stroke(.white.opacity(StreetBoundaryStyle.innerOpacity), style: StrokeStyle(lineWidth: StreetBoundaryStyle.innerWidth, lineCap: .round, lineJoin: .round))
            }
            markers()
        }.mapStyle(.standard(elevation: .realistic, pointsOfInterest: .all, showsTraffic: false))
            .onMapCameraChange { _ in
                guard let area else { return }
                let points = area.vertices.compactMap { proxy.convert($0.mapCoordinate, to: .local) }
                let curve = StreetBoundaryStyle.samples(points)
                let next = curve.compactMap { proxy.convert($0, from: .local) }
                if next.count != boundary.count || zip(next, boundary).contains(where: { abs($0.latitude - $1.latitude) > 1e-8 || abs($0.longitude - $1.longitude) > 1e-8 }) {
                    boundary = next
                    highlight = curve.compactMap { proxy.convert(CGPoint(x: $0.x, y: $0.y + StreetBoundaryStyle.innerOffset), from: .local) }
                }
            }
    }
}
