import SwiftUI
import MapKit

extension GeoCoordinate {
    var mapCoordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
}

struct MapScreen: View {
    @Bindable var model: MapPresentation
    var review = false
    var hiddenImages = false
    var externalToast: String?
    var offline = false
    var bottomBar: AnyView?
    @State private var camera: MapCameraPosition = .automatic
    @Environment(\.openURL) private var openURL

    private var state: VisitLocationState { model.displayState }
    private var toast: Copy? { model.toast(offline: offline, external: externalToast) }
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                map.frame(height: geometry.size.height * 0.82)
                LinearGradient(colors: [.black.opacity(0.63), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 187).allowsHitTesting(false)
                // P-31 のチャットの場所。入力や投稿はこの段では置かない。
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: Color(white: 22/255), location: 0.58)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 297.323).padding(.bottom, ComponentStyle.tabHeight).frame(maxHeight: .infinity, alignment: .bottom).allowsHitTesting(false)
                header.padding(.horizontal, 20).padding(.top, max(geometry.safeAreaInsets.top + 10, 69.7))
                VStack(spacing: 9) {
                    Button {} label: { Image("map-plus").resizable().scaledToFit().frame(width: 21, height: 21).frame(width: 45, height: 45).glassEffect(.regular.tint(Color(white: 0.04)), in: .circle) }
                        .accessibilityIdentifier("map.act.create_pin")
                    Button { Task { await model.locate(review: review) } } label: {
                        Image("map-locate").resizable().scaledToFit().frame(width: 17, height: 17).frame(width: 45, height: 45).glassEffect(.regular.tint(Color(white: 0.04)), in: .circle)
                    }.accessibilityIdentifier("map.act.locate_me")
                }.buttonStyle(.plain)
                    .padding(.top, max(geometry.safeAreaInsets.top + 141, 200.81)).padding(.trailing, 15).frame(maxWidth: .infinity, alignment: .trailing)
                VStack(spacing: 8) {
                    if let toast {
                        Toast(copy: toast, retry: model.notice?.key == "txt.state.offline" ? { Task { await model.refresh(retry: true); await model.visit?.resume() } } : nil)
                            .modifier(OptionalIdentifier(identifier: model.locateFailed ? "map.act.locate_me.st.failed" : nil))
                            .accessibilityIdentifier("map.toast")
                    }
                    if model.street?["area"] == .null {
                        Toast(copy: Copy("txt.map.area_unpublished")).accessibilityIdentifier("map.st.area_unpublished")
                    }
                    if hiddenImages {
                        VStack {
                            CopyText(Copy("txt.icon.hidden_notice"))
                            Button {} label: { CopyText(Copy("txt.icon.replace")) }
                                .accessibilityLabel(Copy("txt.icon.replace").text).accessibilityIdentifier("map.act.replace_image")
                        }.padding().background(.ultraThinMaterial, in: .rect(cornerRadius: 20)).accessibilityIdentifier("map.hidden_image_notice")
                    }
                    if case .loading = model.load { ProgressView() }
                }.font(ComponentStyle.rounded(13)).padding(.horizontal, 15).padding(.top, max(geometry.safeAreaInsets.top + 58, 118))
                if let bottomBar { bottomBar.frame(maxHeight: .infinity, alignment: .bottom) }
                if model.exitVisible {
                    Color.black.opacity(0.32).ignoresSafeArea()
                    ConfirmDialog(title: Copy("txt.exit.title"), detail: Copy("txt.exit.detail"), yes: Copy("txt.exit.confirm"), destructive: true,
                                  onConfirm: { Task { await model.confirmExit() } }, onCancel: model.cancelExit)
                        .accessibilityIdentifier("exit_dialog").frame(maxHeight: .infinity)
                }
                if model.entryVisible {
                    Color.black.opacity(0.32).ignoresSafeArea()
                    EntrySheet(model: model, openSettings: { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } })
                        .padding(.horizontal, 6).padding(.bottom, 5).frame(maxHeight: .infinity, alignment: .bottom)
                }
            }.background(Color(white: 22/255))
                .accessibilityIdentifier(model.load.stateKey)
                .modifier(OptionalIdentifier(identifier: state == .notJoined ? "map.st.not_joined" : nil))
                .modifier(OptionalIdentifier(identifier: state == .observing ? "map.st.observing" : nil))
                .modifier(OptionalIdentifier(identifier: state == .ghost ? "map.st.ghost" : nil))
                .modifier(OptionalIdentifier(identifier: state == .otherDevice ? "map.st.other_device" : nil))
                .modifier(OptionalIdentifier(identifier: offline || toast?.key == "txt.state.offline" ? "map.st.offline" : nil))
                .accessibilityIdentifier("map")
                .onChange(of: model.located) { _, value in
                    if let value { camera = .region(.init(center: value.mapCoordinate, span: .init(latitudeDelta: 0.005, longitudeDelta: 0.005))) }
                }
        }.preferredColorScheme(.dark)
    }
    private var header: some View {
        HStack(spacing: 14) {
            Image("map-logo").resizable().scaledToFit().frame(width: 94, height: 39).accessibilityIdentifier("map.logo")
            HStack(spacing: 2) {
                Image("map-count").resizable().scaledToFit().frame(width: 21.5, height: 21.5)
                if let count = model.presence?["count"].number { Text(verbatim: String(Int(count))) }
                else { Text(verbatim: "—").accessibilityIdentifier("map.street_count.st.unknown") }
            }.font(ComponentStyle.rounded(19.55, .semibold)).padding(.horizontal, 10).frame(height: 37)
                .background(Color(red: 150/255, green: 79/255, blue: 232/255), in: .capsule).accessibilityIdentifier("map.street_count")
            Spacer(minLength: 0)
            GhostToggle(state: [.switchingToGhost, .switchingToPublic].contains(state) ? .switching : model.ghost ? .ghost : .public,
                        currentGhost: model.ghost) { value in Task { await model.selectGhost(value) } }
                .accessibilityIdentifier("map.ghost_toggle")
            Toggle(isOn: Binding(get: { model.showsJoined }, set: { _ in model.requestSwitch(review: review) })) { EmptyView() }
                .labelsHidden().tint(.green).frame(width: 72, height: 37).disabled(model.entryBusy || state == .exiting)
                .modifier(OptionalIdentifier(identifier: model.entryBusy || state == .exiting ? "map.act.entry_switch.st.working" : nil))
                .modifier(OptionalIdentifier(identifier: !model.entryBusy && state != .exiting && !model.showsJoined ? "map.act.entry_switch.st.off" : nil))
                .modifier(OptionalIdentifier(identifier: !model.entryBusy && model.showsJoined ? "map.act.entry_switch.st.on" : nil))
                .accessibilityIdentifier("map.act.entry_switch")
        }
    }
    private var map: some View {
        Map(position: $camera) {
            if let area = model.street?["area"].list.compactMap(\.coordinate), !area.isEmpty {
                MapPolygon(coordinates: area.map(\.mapCoordinate)).foregroundStyle(.clear).stroke(.white.opacity(0.38), lineWidth: 3)
            }
            ForEach(Array((model.street?["stickers"].list ?? []).enumerated()), id: \.offset) { _, sticker in
                if let coordinate = sticker.coordinate {
                    Annotation("", coordinate: coordinate.mapCoordinate, anchor: .bottom) {
                        Image("map-sticker").resizable().scaledToFit().frame(width: 28, height: 38)
                    }
                }
            }
            ForEach(Array(model.activePins.enumerated()), id: \.offset) { _, pin in
                if let coordinate = pin["place"].coordinate {
                    Annotation("", coordinate: coordinate.mapCoordinate, anchor: .bottom) {
                        PinMarker(recruiting: pin["recruiting"].bool, photo: image(pin["host"]["avatar_path"]), host: pin["host"]["name"].string ?? "",
                                  bodyText: pin["body"].string ?? "", arrived: pin["arrived"].list.map { image($0["avatar_path"]) },
                                  count: Int(pin["counts"]["arrived"].number ?? 0), capacity: pin["capacity"].number.map(Int.init), onSelect: model.selectPin)
                            .accessibilityIdentifier("map.pins")
                    }
                }
            }
            ForEach(Array(model.groups.enumerated()), id: \.offset) { index, group in
                if let coordinate = group["center"].coordinate {
                    Annotation("", coordinate: coordinate.mapCoordinate) {
                        if model.expanded == index {
                            ScrollView(.horizontal) {
                                HStack(spacing: 11) {
                                    ForEach(Array(group["members"].list.enumerated()), id: \.offset) { _, member in
                                        image(member["icon_path"], streetIcon: true).resizable().scaledToFill().frame(width: 46, height: 46).clipShape(.circle)
                                            .overlay { Circle().strokeBorder(.white.opacity(0.46), lineWidth: 5) }
                                            .accessibilityIdentifier("map.presence_icons.row")
                                            .contextMenu {
                                                if MapPresentation.reportable(member) {
                                                    Button(role: .destructive) {} label: { CopyText(Copy("txt.report.report")) }
                                                        .accessibilityLabel(Copy("txt.report.report").text).accessibilityIdentifier("map.presence_icons.row.act.report")
                                                }
                                            }
                                    }
                                }.padding(.vertical, 6)
                            }.frame(maxWidth: 230).frame(height: 58).opacity(model.opacity(group)).accessibilityIdentifier("map.st.presence_expanded")
                        } else {
                            PresenceGroup(icons: group["members"].list.prefix(2).map { image($0["icon_path"], streetIcon: true) }, count: group["members"].list.count,
                                          opacity: model.opacity(group)) { model.expand(index) }.accessibilityIdentifier("map.presence_groups")
                        }
                    }
                }
            }
        }.mapStyle(.standard(elevation: .realistic))
            .onTapGesture { model.backgroundTapped() }.accessibilityIdentifier("map.map")
    }
    private func image(_ path: JSONValue, streetIcon: Bool = false) -> Image {
        if let path = path.string, let value = model.images[path] { return Image(uiImage: value) }
        return streetIcon ? Image(DefaultStreetIcon.asset) : Image(uiImage: UIImage())
    }
}

struct EntrySheet: View {
    @Bindable var model: MapPresentation
    let openSettings: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(.white.opacity(0.5)).frame(width: 58, height: 4).padding(.top, 6)
            HStack(spacing: 12) {
                Image("entry-symbol").resizable().scaledToFit().frame(width: 26, height: 21)
                CopyText(Copy("txt.entry.title")).font(ComponentStyle.rounded(21, .semibold)).accessibilityIdentifier("entry.title")
                Spacer()
                Button(action: model.closeEntry) { Image(systemName: "xmark").font(.system(size: 23)).frame(width: 40, height: 40).glassEffect(.regular, in: .circle) }
                    .buttonStyle(.plain).accessibilityLabel(Copy("txt.common.close").text).accessibilityIdentifier("entry.act.close")
            }.foregroundStyle(.white.opacity(0.7)).padding(.horizontal, 32).padding(.top, 12)
            ZStack(alignment: .topTrailing) {
                Image(model.entryStatus == "entry.st.success" ? "entry-success-exit" : "entry-exit").resizable().scaledToFit().frame(width: 113, height: 113).padding(.top, 18)
                HStack(spacing: 8) {
                    Image("entry-count").resizable().scaledToFit().frame(width: 19, height: 19)
                    CopyText(Copy("txt.entry.count_format", String(model.visit?.visitCount ?? Int(model.street?["my_visit_count"].number ?? 0))))
                }.font(ComponentStyle.rounded(14)).foregroundStyle(Color(red: 52/255, green: 199/255, blue: 89/255)).padding(.horizontal, 12).frame(height: 33)
                    .background(.white, in: .capsule).offset(x: 34).accessibilityIdentifier("entry.visit_count")
            }.padding(.top, 20)
            if let name = model.visit?.stickerName { Text(verbatim: name).font(ComponentStyle.rounded(15)).accessibilityIdentifier("entry.sticker_name") }
            Spacer().frame(height: model.visit?.stickerName == nil ? 55 : 35)
            CopyText(model.entryCopy).font(ComponentStyle.rounded(14.66)).multilineTextAlignment(.center).padding(.horizontal, 28)
                .modifier(OptionalIdentifier(identifier: model.entryStatus == "entry.st.reading" ? "entry.st.reading" : nil))
                .modifier(OptionalIdentifier(identifier: model.entryStatus == "entry.st.success" ? "entry.st.success" : nil))
                .modifier(OptionalIdentifier(identifier: model.entryStatus == "entry.st.nfc_failed" ? "entry.st.nfc_failed" : nil))
                .modifier(OptionalIdentifier(identifier: model.entryStatus == "entry.st.network_failed" ? "entry.st.network_failed" : nil))
                .modifier(OptionalIdentifier(identifier: model.entryStatus == "entry.st.location_denied" ? "entry.st.location_denied" : nil))
                .modifier(OptionalIdentifier(identifier: model.entryStatus == "entry.st.review" ? "entry.st.review" : nil))
            if model.entryStatus == "entry.st.location_denied" {
                Button(action: openSettings) { CopyText(Copy("txt.common.open_settings")).font(ComponentStyle.rounded(14, .semibold)).padding(.horizontal, 16).frame(height: 38) }
                    .buttonStyle(.glassProminent).tint(.blue).padding(.top, 12)
                    .accessibilityLabel(Copy("txt.common.open_settings").text).accessibilityIdentifier("entry.act.open_settings")
            } else if model.entryStatus == "entry.st.review" {
                Button(action: model.startEntry) { CopyText(Copy("txt.entry.review_note")).font(ComponentStyle.rounded(14, .semibold)).padding(.horizontal, 16).frame(height: 38) }
                    .buttonStyle(.glassProminent).tint(.blue).padding(.top, 12)
                    .accessibilityLabel(Copy("txt.entry.review_note").text).accessibilityIdentifier("entry.act.review_enter")
            } else if model.entryStatus == "entry.st.success" {
                ZStack {
                    Image("entry-success-ring").resizable().scaledToFit().frame(width: 55, height: 55)
                    Image("entry-success-check").resizable().scaledToFit().frame(width: 24, height: 20)
                }.padding(.top, 20)
            } else if model.entryStatus == "entry.st.reading" {
                Image("entry-status").resizable().frame(width: 191, height: 415).offset(y: -123.5)
                    .frame(width: 55, height: 55).clipShape(.circle).padding(.top, 20)
            }
            Spacer(minLength: 0)
        }.frame(height: 387).background(Color(white: 31/255).opacity(0.92), in: .rect(cornerRadius: 44))
            .glassEffect(.regular, in: .rect(cornerRadius: 44)).accessibilityIdentifier("entry")
    }
}

struct LiveMapScreen: View {
    let session: AppSession
    @Binding var selection: MemberTab
    let hasNotifications: Bool
    @State private var model: MapPresentation?
    @Environment(\.scenePhase) private var phase
    var body: some View {
        Group {
            if let model {
                MapScreen(model: model, review: session.router.account?.review == true,
                          hiddenImages: !(session.router.account?.hiddenImages.isEmpty ?? true),
                          externalToast: session.push?.mapToastKey, offline: session.signals.offline,
                          bottomBar: AnyView(TabBar(selected: selection, hasNotifications: hasNotifications) { selection = $0 }))
                    .task(id: phase) {
                        guard phase == .active else { model.hide(); return }
                        await model.show()
                        while !Task.isCancelled {
                            try? await Task.sleep(for: .seconds(1))
                            guard !Task.isCancelled else { break }
                            await model.tick()
                        }
                    }
                    .onChange(of: session.signals.revision) { _, _ in
                        if session.signals.lastChange == nil || session.signals.lastChange == .pin || session.signals.lastChange == .visibility {
                            Task { await model.refresh(signal: true) }
                        }
                    }
                    .onDisappear { model.hide() }
            } else { ProgressView() }
        }.task(id: session.visit != nil) {
            if model == nil, let visit = session.visit {
                model = MapPresentation(visit: visit, locator: MapLocator(source: PhoneLocationSource()), fetch: { try await session.api($0) })
                model?.fetchImage = { try await session.mapImage(bucket: $0, path: $1) }
            }
        }
    }
}
