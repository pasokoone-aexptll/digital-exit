import SwiftUI
import MapKit

extension GeoCoordinate {
    var mapCoordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
}

struct MapScreen: View {
    @Environment(\.safety) private var safety
    @Bindable var model: MapPresentation
    var chat: ChatPresentation?
    var pins: PinPresentation?
    var review = false
    var hiddenImages = false
    var replaceImage: () -> Void = {}
    var externalToast: String?
    var offline = false
    var bottomBar: AnyView?
    @State private var fullHeight: CGFloat = 0
    @State private var boundary = MapBoundarySnapshot()
    @State private var objectScale: CGFloat = 1
    @State private var presenceCenters: [Int: CGPoint] = [:]
    @State private var viewport = MapViewport()
    @State private var liftPinAboveSheet = false
    @State private var pinLandingRevision = 0
    @State private var pinDragOrigin: CGPoint?
    @State private var previewMarkerHeight = MapPinGeometry.materialHeight
    @Environment(\.accessibilityReduceMotion) private var reducePinMotion
    @Environment(\.openURL) private var openURL

    private var state: VisitLocationState { model.displayState }
    private var toast: Copy? { model.overlayToast ?? chat?.readNotice ?? model.toast(offline: offline, external: externalToast) }
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                if let chat, pins?.surface != .place {
                    ChatBackground(expanded: chat.expanded,
                                   shadeHeight: min(max(fullHeight, geometry.size.height) * 0.45, geometry.size.height))
                        .ignoresSafeArea(.container).allowsHitTesting(false)
                }
                LinearGradient(colors: [.black.opacity(0.63), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 187).allowsHitTesting(false)
                header.opacity(pins?.surface == .place ? 0 : 1).allowsHitTesting(pins?.surface != .place).padding(.horizontal, 20).padding(.top, max(geometry.safeAreaInsets.top + 10, 69.7))
                VStack(spacing: 9) {
                    Button { Task { await pins?.beginCreate() } } label: { Image("map-plus").resizable().scaledToFit().frame(width: 21, height: 21).frame(width: 45, height: 45).glassEffect(.regular, in: .circle) }
                        .accessibilityLabel(Copy("txt.pin.create_title").text).accessibilityIdentifier("map.act.create_pin")
                    Button { Task { await model.locate(review: review) } } label: {
                        Image("map-locate").resizable().scaledToFit().frame(width: 17, height: 17).frame(width: 45, height: 45).glassEffect(.regular, in: .circle)
                    }.accessibilityIdentifier("map.act.locate_me")
                }.buttonStyle(.plain).opacity(chat?.expanded == true || pins?.surface == .place ? 0 : 1).allowsHitTesting(pins?.surface != .place)
                    .padding(.top, max(geometry.safeAreaInsets.top + 141, 200.81)).padding(.trailing, 15).frame(maxWidth: .infinity, alignment: .trailing)
                if let chat, pins?.surface != .place {
                    ChatPanel(model: chat, availableHeight: max(0, max(fullHeight, geometry.size.height) - 132 - ComponentStyle.tabHeight))
                        .frame(height: chat.expanded ? max(0, geometry.size.height - 132 - (chat.keyboard ? 0 : ComponentStyle.tabHeight)) : min(297.323, geometry.size.height - 132))
                        .padding(.bottom, chat.keyboard ? 0 : ComponentStyle.tabHeight)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .modifier(OptionalIdentifier(identifier: chat.expanded ? "map.st.chat_expanded" : nil))
                        .modifier(OptionalIdentifier(identifier: chat.keyboard ? "map.st.keyboard" : nil))
                }
                if chat?.keyboard != true, pins?.surface == nil || pins?.surface == PinPresentation.Surface.none, let bottomBar { bottomBar.frame(maxHeight: .infinity, alignment: .bottom) }
                if let chat, chat.blockTarget != nil {
                    ConfirmDialog(title: Copy("txt.block.confirm"), detail: nil, yes: Copy("txt.block.block"), destructive: true, stacked: true,
                                  onConfirm: { Task { await chat.confirmBlock() } }, onCancel: chat.cancelBlock)
                        .frame(maxHeight: .infinity)
                }
                if model.exitVisible {
                    ConfirmDialog(title: Copy("txt.exit.title"), detail: Copy("txt.exit.detail"), yes: Copy("txt.exit.confirm"), destructive: true,
                                  onConfirm: { Task { await model.confirmExit() } }, onCancel: model.cancelExit)
                        .accessibilityIdentifier("exit_dialog").frame(maxHeight: .infinity)
                }
                if let pins { PinOverlay(model: pins, currentLocation: model.located ?? model.visit?.observer?.latestCoordinate) }
                VStack(spacing: 8) {
                    if let toast {
                        Toast(copy: toast, retry: model.notice?.key == "txt.state.offline" ? { Task { await model.refresh(retry: true); await model.visit?.resume() } } : nil,
                              onClose: { if model.overlayToast != nil { pins?.dismissMapNotice(); model.overlayToast = nil } })
                            .modifier(OptionalIdentifier(identifier: model.locateFailed ? "map.act.locate_me.st.failed" : nil))
                            .accessibilityIdentifier("map.toast")
                            .modifier(OptionalIdentifier(identifier: pins?.surface == .edit && pins?.mapNotice != nil && pins?.area == nil ? "pin_edit.st.area_unpublished" : nil))
                            .modifier(OptionalIdentifier(identifier: pins?.surface == .edit && pins?.mapNotice != nil && pins?.errorWord == "posting_restricted" ? "pin_edit.st.restricted" : nil))
                            .modifier(OptionalIdentifier(identifier: pins?.surface == .edit && pins?.mapNotice != nil && pins?.errorWord == "offline" ? "pin_edit.st.offline" : nil))
                            .modifier(OptionalIdentifier(identifier: pins?.surface == .edit && pins?.mapNotice != nil && pins?.errorWord == "daily_limit" ? "pin_edit.st.daily_limit" : nil))
                            .modifier(OptionalIdentifier(identifier: pins?.surface == .edit && pins?.mapNotice != nil && pins?.errorWord == "active_limit" ? "pin_edit.st.active_limit" : nil))
                            .modifier(OptionalIdentifier(identifier: pins?.surface == .edit && pins?.mapNotice != nil && pins?.errorWord == "recruit_limit" ? "pin_edit.st.recruit_limit" : nil))
                            .modifier(OptionalIdentifier(identifier: pins?.surface == .edit && pins?.mapNotice != nil && pins?.errorWord == "version_conflict" ? "pin_edit.st.version_conflict" : nil))
                            .modifier(OptionalIdentifier(identifier: pins?.surface == .edit && pins?.mapNotice != nil && pins?.errorWord == "invalid_input" ? "pin_edit.st.invalid" : nil))
                            .modifier(OptionalIdentifier(identifier: pins?.surface == .place && pins?.mapNotice != nil ? "pin_place.st.outside" : nil))
                    }
                    if model.street?["area"] == .null {
                        Toast(copy: Copy("txt.map.area_unpublished")).accessibilityIdentifier("map.st.area_unpublished")
                    }
                    if hiddenImages {
                        VStack {
                            CopyText(Copy("txt.icon.hidden_notice"))
                            Button(action: replaceImage) { CopyText(Copy("txt.icon.replace")) }
                                .accessibilityLabel(Copy("txt.icon.replace").text).accessibilityIdentifier("map.act.replace_image")
                        }.padding().background(.ultraThinMaterial, in: .rect(cornerRadius: 20)).accessibilityIdentifier("map.hidden_image_notice")
                    }
                    if case .loading = model.load { ProgressView() }
                }.animation(ToastMotion.animation, value: toast)
                    .animation(ToastMotion.animation, value: model.street?["area"] == .null)
                    .font(ComponentStyle.rounded(13)).padding(.horizontal, 15).padding(.top, max(geometry.safeAreaInsets.top + 58, 118))


            }
            .environment(\.mapToast, MapToastAction { model.overlayToast = $0 })
            .sheet(isPresented: Binding(get: { model.entryVisible }, set: { if !$0 { model.closeEntry() } })) {
                StandardSheet(close: model.closeEntry, identifier: "entry.act.close") {
                    EntrySheet(model: model, openSettings: { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } })
                }
                .presentationDetents([.height(387.134)])
                .presentationBackgroundInteraction(.enabled)
                .presentationDragIndicator(.visible)
                .preferredColorScheme(.dark)
            }.frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                .background(alignment: .top) {
                    map.frame(height: max(geometry.size.height, fullHeight))
                }
                .background(Color(white: 22/255))
                .blur(radius: model.expanded == nil ? 0 : 10)
                .allowsHitTesting(model.expanded == nil)
                .overlay {
                    if let index = model.expanded, model.groups.indices.contains(index) {
                        ExpandedPresence(model: model, members: model.groups[index]["members"].list,
                                         origin: presenceCenters[index] ?? CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2),
                                         image: { image($0, streetIcon: true) })
                    }
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: model.expanded)
                .onAppear { fullHeight = geometry.size.height }
                .onChange(of: geometry.size.height) { _, height in if chat?.keyboard != true { fullHeight = height } }
                .accessibilityIdentifier(model.load.stateKey)
                .modifier(MapStateIdentifier(identifier: state == .notJoined ? "map.st.not_joined" : nil))
                .modifier(MapStateIdentifier(identifier: state == .observing ? "map.st.observing" : nil))
                .modifier(MapStateIdentifier(identifier: state == .ghost ? "map.st.ghost" : nil))
                .modifier(MapStateIdentifier(identifier: state == .otherDevice ? "map.st.other_device" : nil))
                .modifier(MapStateIdentifier(identifier: offline || toast?.key == "txt.state.offline" ? "map.st.offline" : nil))
                .accessibilityIdentifier("map")
                .onChange(of: pins?.selected) { _, value in
                    if let value {
                        var values = model.pins?["pins"].list ?? []
                        values.removeAll { $0["id"] == value.value["id"] }; values.append(value.value)
                        model.pins = .object(["pins": .array(values)])
                    } else { Task { await model.refresh(retry: true) } }
                }
                .onChange(of: pins?.focusRevision, initial: true) { _, _ in
                    if let focus = pins?.focus {
                        liftPinAboveSheet = pins?.surface == .edit
                        // 地図の表示領域の中央より上に置き、sheet のすぐ上を空ける。
                        withAnimation(MapViewport.focusAnimation) { viewport.focus(focus.mapCoordinate, distance: 600, pitch: 50) }
                    }
                }
                .onChange(of: pins?.surface, initial: true) { _, surface in
                    if surface == .place, let center = pins?.placeCenter {
                        withAnimation(MapViewport.focusAnimation) { viewport.focus(center.mapCoordinate, distance: 600) }
                    }
                }
                .onChange(of: model.locateRevision) { _, _ in
                    if let value = model.located {
                        withAnimation(MapViewport.focusAnimation) { viewport.focus(value.mapCoordinate, distance: MapViewport.locateDistance) }
                    }
                }
                .onChange(of: model.street, initial: true) { _, street in
                    let area = street?["area"].list.compactMap(\.coordinate) ?? []
                    let stickers = street?["stickers"].list.compactMap(\.coordinate) ?? []
                    viewport.initialize(points: (area.isEmpty ? stickers : area).map { MKMapPoint($0.mapCoordinate) })
                    boundary.update(vertices: area.map { MKMapPoint($0.mapCoordinate) }, distance: viewport.position.camera?.distance ?? MapObjectStyle.referenceDistance)
                }
        }.preferredColorScheme(.dark)
    }
    private var header: some View {
        HStack(spacing: 14) {
            DenshinLogo(dark: true)
                .background { MapBackdrop().mask { DenshinCutout() } }
                .accessibilityIdentifier("map.logo")
            HStack(spacing: 2) {
                Image("map-count").resizable().scaledToFit().frame(width: 21.5, height: 21.5)
                if let count = model.presence?["count"].number { Text(verbatim: String(Int(count))) }
                else { Text(verbatim: "—").scaleEffect(x: 0.65, y: 1).frame(width: 14).padding(.horizontal, 2).accessibilityIdentifier("map.street_count.st.unknown") }
            }.font(ComponentStyle.rounded(19.55, .semibold)).padding(.horizontal, 10).frame(height: 37)
                .glassEffect(.regular.tint(Color(red: 150/255, green: 79/255, blue: 232/255)), in: .capsule).accessibilityIdentifier("map.street_count")
            Spacer(minLength: 0)
            GhostToggle(state: [.switchingToGhost, .switchingToPublic].contains(state) ? .switching : model.ghost ? .ghost : .public,
                        currentGhost: model.ghost) { value in Task { await model.selectGhost(value) } }
                .accessibilityIdentifier("map.ghost_toggle")
            EntrySwitch(isOn: model.showsJoined, changed: { model.requestSwitch(review: review) })
                .fixedSize().padding(.horizontal, 8).frame(height: 37).glassEffect(.regular, in: .capsule).disabled(model.entryBusy || state == .exiting)
                .modifier(OptionalIdentifier(identifier: model.entryBusy || state == .exiting ? "map.act.entry_switch.st.working" : nil))
                .modifier(OptionalIdentifier(identifier: !model.entryBusy && state != .exiting && !model.showsJoined ? "map.act.entry_switch.st.off" : nil))
                .modifier(OptionalIdentifier(identifier: !model.entryBusy && model.showsJoined ? "map.act.entry_switch.st.on" : nil))
                .accessibilityIdentifier("map.act.entry_switch")
        }
    }
    private var map: some View {
        MapReader { proxy in
            Map(position: $viewport.position, interactionModes: pinDragOrigin == nil ? .all : []) {
                UserAnnotation()
                if !boundary.points.isEmpty {
                    MapPolyline(points: boundary.points)
                        .stroke(Color(white: MapBoundaryStyle.outerGray).opacity(MapBoundaryStyle.outerOpacity), style: StrokeStyle(lineWidth: MapBoundaryStyle.outerWidth * boundary.scale, lineCap: .round, lineJoin: .round))
                        .mapOverlayLevel(level: .aboveRoads)
                    MapPolyline(points: boundary.points)
                        .stroke(.white.opacity(MapBoundaryStyle.innerOpacity), style: StrokeStyle(lineWidth: MapBoundaryStyle.innerWidth * boundary.scale, lineCap: .round, lineJoin: .round))
                        .mapOverlayLevel(level: .aboveRoads)
                }
            }.mapStyle(.standard(elevation: .realistic))
                .environment(\.colorScheme, .dark)
                .modifier(MapStateIdentifier(identifier: pins?.surface == .place ? "pin_place.map" : nil))
                .onMapCameraChange(frequency: .onEnd) { context in
                    let area = model.street?["area"].list.compactMap(\.coordinate) ?? []
                    boundary.update(vertices: area.map { MKMapPoint($0.mapCoordinate) }, distance: context.camera.distance)
                    guard liftPinAboveSheet, let focus = pins?.draft.place,
                          let point = proxy.convert(focus.mapCoordinate, to: .local),
                          let center = proxy.convert(CGPoint(x: point.x, y: point.y + point.y - (fullHeight - 386 - 50)), from: .local) else { return }
                    liftPinAboveSheet = false
                    withAnimation(MapViewport.focusAnimation) {
                        viewport.position = .camera(MapCamera(centerCoordinate: center, distance: context.camera.distance,
                                                   heading: context.camera.heading, pitch: context.camera.pitch))
                    }
                }
                .onMapCameraChange(frequency: .continuous) { context in
                    objectScale = MapObjectStyle.scale(distance: context.camera.distance)
                    presenceCenters = Dictionary(uniqueKeysWithValues: model.groups.enumerated().compactMap { index, group in
                        guard let point = group["center"].coordinate, let screen = proxy.convert(point.mapCoordinate, to: .local) else { return nil }
                        return (index, screen)
                    })
                }
                .simultaneousGesture(SpatialTapGesture().onEnded { value in
                    model.backgroundTapped()
                    guard let pins, pins.surface == .place, pinDragOrigin == nil,
                          let coordinate = proxy.convert(value.location, from: .local) else { return }
                    pins.candidate = .init(latitude: coordinate.latitude, longitude: coordinate.longitude)
                    pinLandingRevision += 1
                })
                .overlay {
                    GeometryReader { _ in
                        ForEach(Array((model.street?["stickers"].list ?? []).enumerated()), id: \.offset) { _, sticker in
                            if let coordinate = sticker.coordinate {
                                if let point = proxy.convert(coordinate.mapCoordinate, to: .local) {
                                    Group {
                                    Button {} label: { StickerPoint() }
                                        .buttonStyle(MapObjectButtonStyle())
                                        .scaleEffect(objectScale, anchor: .bottom)
                                    }.fixedSize().frame(width: 0, height: 0, alignment: .bottom).position(point)
                                }
                            }
                        }
                        if let pins, let place = pins.previewPlace,
                           let point = proxy.convert(place.mapCoordinate, to: .local) {
                            if pins.surface == .place {
                                PinPlacementRing(landed: true, dragging: pinDragOrigin != nil)
                                    .position(x: point.x, y: point.y + 16).allowsHitTesting(false)
                            }
                            PinMarker(recruiting: pins.draft.recruiting, photo: pins.photo(pins.draftHost), host: pins.draftHost["name"].string ?? "", bodyText: pins.draft.body, arrived: [], count: 0, capacity: pins.previewCapacity, onSelect: {}, preview: true)
                                // 印の実寸をタッチ領域に保ち、地図のパンの開始より先に掴む。
                                .contentShape(.rect)
                                .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("pin-place-map"))
                                    .onChanged { value in
                                        guard pins.surface == .place else { return }
                                        if pinDragOrigin == nil { pinDragOrigin = point }
                                        guard let origin = pinDragOrigin else { return }
                                        let target = CGPoint(x: origin.x + value.translation.width, y: origin.y + value.translation.height)
                                        if let coordinate = proxy.convert(target, from: .local) {
                                            pins.candidate = .init(latitude: coordinate.latitude, longitude: coordinate.longitude)
                                        }
                                    }.onEnded { _ in pinDragOrigin = nil })
                                .scaleEffect(objectScale * MapObjectStyle.markerScale, anchor: pins.draft.recruiting ? MapPinGeometry.contactAnchor : .bottom)
                                .keyframeAnimator(initialValue: CGFloat.zero, trigger: pinLandingRevision) { [reducePinMotion] content, offset in
                                    content.offset(y: reducePinMotion ? 0 : offset)
                                } keyframes: { _ in
                                    MoveKeyframe(-64)
                                    CubicKeyframe(0, duration: 0.46)
                                }
                                .fixedSize()
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { previewMarkerHeight = $0 }
                                .position(x: point.x, y: point.y - previewMarkerHeight / 2 + (pins.draft.recruiting ? MapPinGeometry.contactInset * objectScale * MapObjectStyle.markerScale : 0))
                                .onAppear { if pins.surface == .place { pinLandingRevision += 1 } }
                                .accessibilityIdentifier("pin_edit.preview")
                                .allowsHitTesting(pins.surface == .place)
                        }
                        ForEach(Array(model.activePins.enumerated()), id: \.offset) { _, pin in
                            if pin["id"] != pins?.draft.original?.value["id"] || pins?.previewPlace == nil,
                               let coordinate = pin["place"].coordinate {
                                if let point = proxy.convert(coordinate.mapCoordinate, to: .local) {
                                    PinMarker(recruiting: pin["recruiting"].bool, photo: image(pin["host"].storageImage()), host: pin["host"]["name"].string ?? "",
                                              bodyText: pin["body"].string ?? "", arrived: pin["arrived"].list.map { image($0.storageImage()) },
                                              count: Int(pin["counts"]["arrived"].number ?? 0), capacity: pin["capacity"].number.map(Int.init), onSelect: {
                                                  Task { await pins?.open(PinRecord(value: pin)) }
                                              })
                                        .scaleEffect(objectScale * MapObjectStyle.markerScale, anchor: pin["recruiting"].bool ? MapPinGeometry.contactAnchor : .bottom)
                                        .fixedSize().frame(width: 0, height: 0, alignment: .bottom)
                                        .position(x: point.x, y: point.y + (pin["recruiting"].bool ? MapPinGeometry.contactInset * objectScale * MapObjectStyle.markerScale : 0))
                                        .accessibilityIdentifier("map.pins").allowsHitTesting(pins?.surface != .place)
                                }
                            }
                        }
                        ForEach(Array(model.groups.enumerated()), id: \.offset) { index, group in
                            if let coordinate = group["center"].coordinate {
                                if let point = proxy.convert(coordinate.mapCoordinate, to: .local) {
                                    MapPresenceGroup(icons: group["members"].list.map { image($0.storageImage("icon", bucket: "street-icons"), streetIcon: true) }, count: group["members"].list.count,
                                                  opacity: model.opacity(group)) { model.presenceTapped(index) }
                                        .simultaneousGesture(LongPressGesture().onEnded { _ in model.presenceLongPressed(index) })
                                        .scaleEffect(objectScale * MapObjectStyle.markerScale)
                                        .opacity(model.expanded == index ? 0 : 1)
                                        .fixedSize().position(point)
                                        .accessibilityIdentifier("map.presence_groups").allowsHitTesting(pins?.surface != .place)
                                }
                            }
                        }
                    }
                }
                .environment(\.mapTouchDown, model.touchDown)

                .coordinateSpace(name: "pin-place-map")
                .accessibilityIdentifier("map.map")
        }
    }
    private func image(_ path: StorageImage?, streetIcon: Bool = false) -> Image {
        if let path, let value = model.images[path] { return Image(uiImage: value) }
        return streetIcon ? DefaultStreetIcon.image : Image(uiImage: UIImage())
    }
}

struct EntrySheet: View {
    @Bindable var model: MapPresentation
    let openSettings: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                EntryExitIcon(success: model.entryStatus == "entry.st.success").padding(.top, 18)
                CurvedBubble {
                    HStack(spacing: 8) {
                        Image("entry-count").resizable().scaledToFit().frame(width: 19, height: 19)
                        CopyText(Copy("txt.entry.count_format", String(model.visit?.visitCount ?? Int(model.street?["my_visit_count"].number ?? 0))))
                    }.font(ComponentStyle.rounded(14)).foregroundStyle(Color(red: 52/255, green: 199/255, blue: 89/255))
                }.offset(x: 34).accessibilityIdentifier("entry.visit_count")
            }.padding(.top, 20)
            if let name = model.stickerName {
                Text(verbatim: name).font(ComponentStyle.rounded(15)).padding(.horizontal, 12).padding(.vertical, 6)
                    .glassEffect(.regular, in: .capsule).padding(.top, 8).accessibilityIdentifier("entry.sticker_name")
            }
            Spacer().frame(height: model.stickerName == nil ? 55 : 35)
            CopyText(model.entryCopy).font(ComponentStyle.rounded(14.66)).multilineTextAlignment(.center).padding(.horizontal, 28)
                .modifier(OptionalIdentifier(identifier: model.entryStatus == "entry.st.reading" ? "entry.st.reading" : nil))
                .modifier(OptionalIdentifier(identifier: model.entryStatus == "entry.st.success" ? "entry.st.success" : nil))
                .modifier(OptionalIdentifier(identifier: model.entryStatus == "entry.st.nfc_failed" ? "entry.st.nfc_failed" : nil))
                .modifier(OptionalIdentifier(identifier: model.entryStatus == "entry.st.network_failed" ? "entry.st.network_failed" : nil))
                .modifier(OptionalIdentifier(identifier: model.entryStatus == "entry.st.location_denied" ? "entry.st.location_denied" : nil))
                .modifier(OptionalIdentifier(identifier: model.entryStatus == "entry.st.review" ? "entry.st.review" : nil))
            if model.entryStatus == "entry.st.location_denied" {
                Spacer(minLength: 0)
                SheetCornerActions { Button(action: openSettings) { CopyText(Copy("txt.common.open_settings")).font(ComponentStyle.rounded(14, .semibold)).padding(.horizontal, 16).frame(height: 37.149).modifier(SheetActionGlass(tint: Color(red: 13/255, green: 122/255, blue: 1))) }
                    .buttonStyle(.plain).padding(.top, 12)
                    .accessibilityLabel(Copy("txt.common.open_settings").text).accessibilityIdentifier("entry.act.open_settings") }
            } else if model.entryStatus == "entry.st.review" {
                Spacer(minLength: 0)
                SheetCornerActions { Button(action: model.startEntry) { CopyText(Copy("txt.entry.review_note")).font(ComponentStyle.rounded(14, .semibold)).padding(.horizontal, 14).frame(height: 41.06).modifier(SheetActionGlass(tint: Color(red: 13/255, green: 122/255, blue: 1))) }
                    .buttonStyle(.plain).padding(.top, 12)
                    .accessibilityLabel(Copy("txt.entry.review_note").text).accessibilityIdentifier("entry.act.review_enter") }
            } else if model.entryStatus == "entry.st.success" {
                ZStack {
                    Image("entry-success-ring").resizable().scaledToFit().frame(width: 55, height: 55)
                    Image("entry-success-check").resizable().scaledToFit().frame(width: 24, height: 20)
                }.padding(.top, 20)
            } else if model.entryStatus == "entry.st.reading" {
                EntryReadingSymbol().frame(width: 55, height: 55).padding(.top, 20)
            }
            if model.entryStatus != "entry.st.review" && model.entryStatus != "entry.st.location_denied" { Spacer(minLength: 0) }
        }.accessibilityIdentifier("entry")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
            HStack(spacing: 12) {
                Image("entry-symbol").resizable().scaledToFit().frame(width: 26, height: 21)
                CopyText(Copy("txt.entry.title")).font(ComponentStyle.rounded(21, .semibold)).accessibilityIdentifier("entry.title")

            }.foregroundStyle(.white.opacity(0.7)).padding(.leading, 8).fixedSize()
                }.sharedBackgroundVisibility(.hidden)
            }
    }
}

enum EntryExitStyle {
    // Figma I179:26757;71:4118 / I71:5083;71:4159。効果も表示寸法に合わせる。
    static let side: CGFloat = 124
    static let designSide: CGFloat = 113.373
    static let scale = side / designSide
    static let borderWidth = 0.977612 * scale
    static let shadowOffset = 3.91045 * scale
    static let shadowBlur = 1.95522 * scale
    static let shadowOpacity = 0.25
    static let readingOpacity = 0.63
    static let readingBorderOpacity = 0.30
    static let successBorderOpacity = 0.31
    static let successColor = Color(red: 52/255, green: 199/255, blue: 89/255)
    // SVGマスクを円周方向に収縮させ、内側だけのふちを作る。
    static let borderSamples = 32
}

struct EntryExitIcon: View {
    let success: Bool

    private var mask: some View {
        Image(success ? "entry-success-exit" : "entry-exit")
            .renderingMode(.template).resizable().scaledToFit().foregroundStyle(.white)
    }

    // 余白を含む反転マスク。上端の外側もぼかすため、影の範囲を先に広げる。
    private var inverse: some View {
        Rectangle().fill(.white)
            .padding(-EntryExitStyle.shadowBlur * 4)
            .overlay { mask.blendMode(.destinationOut) }
            .compositingGroup()
    }

    var body: some View {
        (success ? EntryExitStyle.successColor : Color.white.opacity(EntryExitStyle.readingOpacity))
            .mask(mask)
            .overlay {
                Color.black.opacity(EntryExitStyle.shadowOpacity)
                    .mask {
                        inverse
                            .offset(y: EntryExitStyle.shadowOffset)
                            .blur(radius: EntryExitStyle.shadowBlur)
                    }
                    .mask(mask)
            }
            .overlay {
                Color.white.opacity(success ? EntryExitStyle.successBorderOpacity : EntryExitStyle.readingBorderOpacity)
                    .mask {
                        ZStack {
                            ForEach(0..<EntryExitStyle.borderSamples, id: \.self) { index in
                                let angle = Double(index) * 2 * .pi / Double(EntryExitStyle.borderSamples)
                                inverse.offset(x: cos(angle) * EntryExitStyle.borderWidth,
                                               y: sin(angle) * EntryExitStyle.borderWidth)
                            }
                        }.compositingGroup()
                    }
                    .mask(mask)
            }
            .frame(width: EntryExitStyle.side, height: EntryExitStyle.side)
            .accessibilityHidden(true)
    }
}

struct LiveMapScreen: View {
    let session: AppSession
    @Binding var selection: MemberTab
    let hasNotifications: Bool
    var pins: PinPresentation?
    var replaceImage: () -> Void = {}
    @State private var model: MapPresentation?
    @State private var chat: ChatPresentation?
    @Environment(\.scenePhase) private var phase
    var body: some View {
        Group {
            if let model {
                MapScreen(model: model, chat: chat, pins: pins, review: session.router.account?.review == true,
                          hiddenImages: !(session.router.account?.hiddenImages.isEmpty ?? true), replaceImage: replaceImage,
                          externalToast: session.push?.mapToastKey, offline: session.signals.offline,
                          bottomBar: AnyView(TabBar(selected: selection, hasNotifications: hasNotifications) { selection = $0 }))
                    .task(id: phase) {
                        guard phase == .active else { model.hide(); chat?.hide(); return }
                        await model.show()
                        if let now = try? await session.visit?.serverClock.now() { chat?.now = now }
                        await chat?.show()
                        while !Task.isCancelled {
                            try? await Task.sleep(for: .seconds(1))
                            guard !Task.isCancelled else { break }
                            await model.tick()
                            await chat?.tick(now: try? await session.visit?.serverClock.now())
                        }
                    }
                    .onChange(of: session.signals.revision) { _, _ in
                        if session.signals.lastChange == nil || session.signals.lastChange == .pin || session.signals.lastChange == .visibility {
                            Task { await model.refresh(signal: true) }
                        }
                    }
                    .onChange(of: session.signals.revision) { _, _ in
                        if session.signals.lastChange == nil || session.signals.lastChange == .chat || session.signals.lastChange == .visibility {
                            Task { await chat?.refresh(signal: true) }
                        }
                    }
                    .onDisappear { model.hide(); chat?.hide() }
            } else { ProgressView() }
        }.task(id: session.visit != nil) {
            if model == nil, let visit = session.visit {
                model = MapPresentation(visit: visit, locator: MapLocator(source: PhoneLocationSource()), fetch: { try await session.api($0) })
                let commands = CommandClient(api: visit.api, intent: visit.store, connection: session.connection, clock: visit.serverClock)
                let currentTime: @MainActor () async throws -> Date = {
                    if await visit.serverClock.needsSynchronization() {
                        try await visit.serverClock.synchronize(using: visit.api, connection: session.connection)
                    }
                    return try await visit.serverClock.now()
                }
                chat = ChatPresentation(serverNow: currentTime, offline: { session.connection.offline }, restrictedUntil: { session.router.account?.restrictedUntil },
                    refreshAccount: { await session.router.refresh() }, api: { try await session.api($0, $1) },
                    submit: { payload in
                        _ = try await currentTime()
                        return try await commands.submit(kind: .chatSend, body: payload)
                    })
                chat?.fetchImage = { try await session.mapImage($0) }
                model?.fetchImage = { try await session.mapImage($0) }
            }
        }
    }
}

// Figma map 44:1790/44:1791。画面上だけを丸め、サーバーの頂点・位置判定は変えない。
enum StreetBoundaryStyle {
    static let radius: CGFloat = 37.149253845214844
    static let outerWidth: CGFloat = 13.686567306518555
    static let innerWidth: CGFloat = 8.798507690429688
    static let innerOffset: CGFloat = 0.97761
    static let outerGray = 0.06435922533273697
    static let outerOpacity = 0.6100000143051147
    static let innerOpacity = 0.25

    static func path(_ points: [CGPoint], scale: CGFloat = 1, radius: CGFloat = Self.radius) -> Path {
        guard points.count >= 3 else { return Path() }
        var path = Path()
        let first = points[0], last = points[points.count - 1]
        path.move(to: CGPoint(x: (first.x + last.x) / 2, y: (first.y + last.y) / 2))
        for index in points.indices {
            let previous = points[(index + points.count - 1) % points.count]
            let vertex = points[index], next = points[(index + 1) % points.count]
            let a = hypot(previous.x - vertex.x, previous.y - vertex.y)
            let b = hypot(next.x - vertex.x, next.y - vertex.y)
            guard a > 0, b > 0 else { continue }
            let cosine = max(-1, min(1, ((previous.x - vertex.x) * (next.x - vertex.x) + (previous.y - vertex.y) * (next.y - vertex.y)) / (a * b)))
            let halfAngle = acos(cosine) / 2
            // 短い辺では隣の角と重ならない半径まで縮める。
            let cornerRadius = min(radius * scale, min(a, b) / 2 * tan(halfAngle))
            if cornerRadius.isFinite && cornerRadius > 0 && cosine > -1 {
                path.addArc(tangent1End: vertex, tangent2End: next, radius: cornerRadius)
            } else { path.addLine(to: vertex) }
        }
        path.closeSubpath()
        return path
    }
    // MapKit の線として載せ、PIN・ステッカーより背面に置く。曲線だけを描画用に分割する。
    static func samples(_ points: [CGPoint], radius: CGFloat = Self.radius) -> [CGPoint] {
        var result: [CGPoint] = []
        var current = CGPoint.zero
        var start = CGPoint.zero
        path(points, radius: radius).cgPath.applyWithBlock { pointer in
            let element = pointer.pointee
            switch element.type {
            case .moveToPoint:
                current = element.points[0]; start = current; result.append(current)
            case .addLineToPoint:
                current = element.points[0]; result.append(current)
            case .addQuadCurveToPoint, .addCurveToPoint:
                let origin = current
                let control = element.points[0]
                let cubic = element.type == .addCurveToPoint
                let end = element.points[cubic ? 2 : 1]
                for step in 1...24 {
                    let t = CGFloat(step) / 24, u = 1 - t
                    if cubic {
                        let second = element.points[1]
                        result.append(CGPoint(x: u*u*u*origin.x + 3*u*u*t*control.x + 3*u*t*t*second.x + t*t*t*end.x,
                                              y: u*u*u*origin.y + 3*u*u*t*control.y + 3*u*t*t*second.y + t*t*t*end.y))
                    } else {
                        result.append(CGPoint(x: u*u*origin.x + 2*u*t*control.x + t*t*end.x,
                                              y: u*u*origin.y + 2*u*t*control.y + t*t*end.y))
                    }
                }
                current = end
            case .closeSubpath: result.append(start); current = start
            @unknown default: break
            }
        }
        return result
    }

}

// 見た目だけの値。距離2000で1倍、下限0.55／上限1.45の log-distance sigmoid。
enum MapObjectStyle {
    static let minimum: CGFloat = 0.55
    static let maximum: CGFloat = 1.45
    static let referenceDistance = 2000.0
    static let steepness = 1.4
    static let pressedScale: CGFloat = 1.08
    static let markerScale: CGFloat = 0.82
    static func scale(distance: Double) -> CGFloat {
        minimum + (maximum - minimum) / (1 + pow(max(0, distance) / referenceDistance, steepness))
    }
}
struct MapPressState {
    private(set) var pressed = false
    var scale: CGFloat { pressed ? MapObjectStyle.pressedScale : 1 }
    mutating func update(_ value: Bool, feedback: () -> Void) {
        if value && !pressed { feedback() }
        pressed = value
    }
}
private struct MapTouchDownKey: EnvironmentKey {
    static let defaultValue: @MainActor @Sendable () -> Void = {}
}
extension EnvironmentValues {
    var mapTouchDown: @MainActor @Sendable () -> Void {
        get { self[MapTouchDownKey.self] }
        set { self[MapTouchDownKey.self] = newValue }
    }
}
struct MapObjectButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(MapPressEffect(pressed: configuration.isPressed))
    }
}
private struct MapPressEffect: ViewModifier {
    let pressed: Bool
    @Environment(\.mapTouchDown) private var feedback
    @State private var state = MapPressState()
    func body(content: Content) -> some View {
        content.scaleEffect(state.scale, anchor: .bottom)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: state.pressed)
            .onChange(of: pressed) { _, value in state.update(value, feedback: feedback) }
    }
}

private struct StickerPoint: View {
    var body: some View {
        ZStack(alignment: .top) {
            Color.clear.glassEffect(.regular, in: StickerOutline())
            Image("map-sticker-glyph").resizable().scaledToFit().frame(width: 7.871, height: 12.32)
                .frame(width: 22.4, height: 22.4).background(.black.opacity(0.27), in: .circle).padding(.top, 2.8)
        }.frame(width: 28, height: 37.8)
    }
}
// Figma の28pt円と下端の尾からなる印。材質は native Liquid Glass。
private struct StickerOutline: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.maxY))
        p.addCurve(to: CGPoint(x: 0, y: 14), control1: CGPoint(x: 10, y: 28), control2: CGPoint(x: 0, y: 25))
        p.addArc(center: CGPoint(x: 14, y: 14), radius: 14, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addCurve(to: CGPoint(x: r.midX, y: r.maxY), control1: CGPoint(x: 28, y: 25), control2: CGPoint(x: 18, y: 28))
        p.closeSubpath(); return p
    }
}

private struct ExpandedPresence: View {
    @Environment(\.safety) private var safety
    let model: MapPresentation
    let members: [JSONValue]
    let origin: CGPoint
    let image: (StorageImage?) -> Image
    @State private var unfolded = false
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.clear.contentShape(.rect).onTapGesture { model.backgroundTapped() }
                ScrollView(.horizontal) {
                    HStack(spacing: unfolded ? 11 : -35) {
                        ForEach(Array(members.enumerated()), id: \.offset) { _, member in
                            if MapPresentation.reportable(member) {
                                Menu {
                                    Button(role: .destructive) { safety?.openReport(.icon(member)) } label: { CopyText(Copy("txt.report.report")) }
                                        .accessibilityIdentifier("map.presence_icons.row.act.report")
                                } label: { PresenceIcon(image: image(member.storageImage("icon", bucket: "street-icons")), side: 46) }
                                    .accessibilityIdentifier("map.presence_icons.row")
                            } else {
                                PresenceIcon(image: image(member.storageImage("icon", bucket: "street-icons")), side: 46).accessibilityIdentifier("map.presence_icons.row")
                            }
                        }
                    }.padding(.vertical, 6)
                }.scrollIndicators(.hidden).fixedSize(horizontal: false, vertical: true)
                    .frame(width: min(CGFloat(members.count) * 57 - 11, geometry.size.width - 32))
                    .position(unfolded ? CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2) : origin)
            }.onAppear { withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { unfolded = true } }
        }.accessibilityIdentifier("map.st.presence_expanded")
    }
}

// UIKit の公開 API で背景だけにぼかしを適用する。Material の全面適用で
// 地図を塗りつぶさないよう、効果の進行度を見比べ用の視覚値として固定する。
struct MapBackdrop: UIViewRepresentable {
    final class Surface: UIVisualEffectView {
        private var animator: UIViewPropertyAnimator?
        init() {
            super.init(effect: nil)
            isUserInteractionEnabled = false
            let animator = UIViewPropertyAnimator(duration: 1, curve: .linear) { [weak self] in
                self?.effect = UIBlurEffect(style: .systemUltraThinMaterialDark)
            }
            animator.fractionComplete = 0.35
            self.animator = animator
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        isolated deinit { animator?.stopAnimation(true) }
    }
    func makeUIView(context: Context) -> Surface { Surface() }
    func updateUIView(_ uiView: Surface, context: Context) {}
}


// R8 の sheet／場所選択も、この環境値を通して地図上の固定位置へ通知する。
struct MapToastAction {
    var call: @MainActor (Copy?) -> Void = { _ in }
    @MainActor func callAsFunction(_ copy: Copy?) { call(copy) }
}
private struct MapToastKey: EnvironmentKey {
    static let defaultValue = MapToastAction()
}
extension EnvironmentValues {
    var mapToast: MapToastAction {
        get { self[MapToastKey.self] }
        set { self[MapToastKey.self] = newValue }
    }
}

// オーナーの4人の見本：直径に対する中心間隔は約0.42、右の写真が手前。
enum MapPresenceLayout {
    static let side: CGFloat = 58
    static let step: CGFloat = side * 0.42
    static func width(count: Int) -> CGFloat { count > 0 ? side + CGFloat(count - 1) * step : 0 }
}
private struct MapPresenceGroup: View {
    let icons: [Image]
    let count: Int
    let opacity: Double
    let onSelect: () -> Void
    var label: Copy { Copy("txt.map.presence_label", String(count)) }
    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 0) {
                MarkerBubble(text: label.text, presence: true).accessibilityIdentifier("cmp.presence_group.label")
                HStack(spacing: MapPresenceLayout.step - MapPresenceLayout.side) {
                    ForEach(Array(icons.enumerated()), id: \.offset) { _, icon in
                        PresenceIcon(image: icon, side: MapPresenceLayout.side)
                    }
                }.frame(width: MapPresenceLayout.width(count: icons.count))
                    .accessibilityIdentifier("cmp.presence_group.icons")
            }.fixedSize().opacity(opacity).accessibilityIdentifier("cmp.presence_group.opacity")
        }.buttonStyle(MapObjectButtonStyle()).accessibilityLabel(label.text).accessibilityIdentifier("cmp.presence_group")
    }
}

// 状態ラベルの有無で MapKit のビューを別の枝に作り直さない。
private struct MapStateIdentifier: ViewModifier {
    let identifier: String
    init(identifier: String?) { self.identifier = identifier ?? "" }
    func body(content: Content) -> some View {
        content.accessibilityIdentifier(identifier)
    }
}

struct MapViewport {
    static let focusAnimation = Animation.smooth(duration: 0.6)
    static let pitch = 55.0
    static let locateDistance = 350.0
    static let minimumDistance = 700.0
    static let fitMultiplier = 4.5
    var position: MapCameraPosition = .automatic
    private(set) var initialized = false

    mutating func initialize(points: [MKMapPoint]) {
        guard !initialized else { return }
        if position.positionedByUser { initialized = true; return }
        guard let first = points.first else { return }
        let rect = points.dropFirst().reduce(MKMapRect(origin: first, size: MKMapSize(width: 0, height: 0))) {
            $0.union(MKMapRect(origin: $1, size: MKMapSize(width: 0, height: 0)))
        }
        let center = MKMapPoint(x: rect.midX, y: rect.midY).coordinate
        let span = max(rect.width, rect.height) * MKMetersPerMapPointAtLatitude(center.latitude)
        focus(center, distance: max(Self.minimumDistance, span * Self.fitMultiplier))
    }
    mutating func focus(_ center: CLLocationCoordinate2D, distance: Double, pitch: Double = Self.pitch) {
        initialized = true
        position = .camera(MapCamera(centerCoordinate: center, distance: distance, pitch: pitch))
    }
}

// 地図座標で丸める。画面への投影結果を線に戻さず、パン・回転・pitch は MapKit に任せる。
enum MapBoundaryStyle {
    static let outerWidth: CGFloat = 8
    static let innerWidth: CGFloat = 4
    static let outerGray = 16.0 / 255
    static let outerOpacity = 0.61
    static let innerOpacity = 0.25
    static let maximumRadius = 3.0
    static func radius(distance: Double) -> Double { min(maximumRadius, max(0, distance) / 1000) }
    static func points(_ vertices: [MKMapPoint], distance: Double) -> [MKMapPoint] {
        guard vertices.count >= 3 else { return [] }
        let origin = vertices[0]
        let local = vertices.map { CGPoint(x: $0.x - origin.x, y: $0.y - origin.y) }
        let radius = radius(distance: distance) * MKMapPointsPerMeterAtLatitude(origin.coordinate.latitude)
        return StreetBoundaryStyle.samples(local, radius: radius).map { MKMapPoint(x: $0.x + origin.x, y: $0.y + origin.y) }
    }
}

// 操作終了時だけ段階的に更新し、同じ段階・頂点なら点配列と線幅を保持する。
struct MapBoundarySnapshot {
    static let distanceRatio = 1.25
    private var vertices: [MKMapPoint] = []
    private var distanceStep: Int?
    private(set) var points: [MKMapPoint] = []
    private(set) var scale: CGFloat = 1

    mutating func update(vertices: [MKMapPoint], distance: Double) {
        let step = Int((log(max(1, distance) / MapObjectStyle.referenceDistance) / log(Self.distanceRatio)).rounded())
        guard !self.vertices.elementsEqual(vertices, by: { $0.x == $1.x && $0.y == $1.y }) || distanceStep != step else { return }
        self.vertices = vertices
        distanceStep = step
        let settledDistance = MapObjectStyle.referenceDistance * pow(Self.distanceRatio, Double(step))
        points = MapBoundaryStyle.points(vertices, distance: settledDistance)
        scale = MapObjectStyle.scale(distance: settledDistance)
    }
}

// 標準 UISwitch の実寸をレイアウトへ返し、外側の Glass は左右同じ余白で包む。
struct EntrySwitch: UIViewRepresentable {
    let isOn: Bool
    let changed: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    func makeCoordinator() -> Coordinator { Coordinator(changed: changed) }
    func makeUIView(context: Context) -> UISwitch {
        let control = UISwitch()
        control.addTarget(context.coordinator, action: #selector(Coordinator.valueChanged), for: .valueChanged)
        return control
    }
    func updateUIView(_ control: UISwitch, context: Context) {
        context.coordinator.changed = changed
        control.setOn(isOn, animated: control.window != nil)
        control.isEnabled = isEnabled
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISwitch, context: Context) -> CGSize? {
        uiView.sizeThatFits(.zero)
    }
    final class Coordinator {
        var changed: () -> Void
        init(changed: @escaping () -> Void) { self.changed = changed }
        @objc func valueChanged() { changed() }
    }
}
