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
    @State private var boundary = MapBoundary()
    @State private var objectScale: CGFloat = MapViewport.memory.map { MapObjectStyle.scale(distance: $0.camera.distance) } ?? 1
    @State private var presenceCenters: [Int: CGPoint] = [:]
    // PIN を押したときは MapKit の選択で受ける（印が指を取らないので、地図の2本指の操作が効く）。
    @State private var mapSelection: String?
    // 指が触れている地図の上のもの（少し大きくする）。PIN の大きさは押した所を調べるために覚えておく。
    @State private var pressedObject: String?
    @State private var pinSizes: [String: CGSize] = [:]
    @State private var viewport = MapViewport.remembered()
    @State private var pinDragging = false
    @State private var pinLandedAt = Date.now
    @State private var chatOwnsKeyboard = false
    @State private var focusedOnce = false
    private var keyboard: KeyboardInset { KeyboardInset.shared }
    // チャットの入力中だけ、キーボードと同じ動きで持ち上げる。タブはキーボードの後ろに残す。
    // キーボードと入力欄の間は、入力欄の左右の余白（14）と同じにする。
    private var chatLift: CGFloat { chatOwnsKeyboard ? max(ComponentStyle.tabHeight, keyboard.visibleHeight) : ComponentStyle.tabHeight }
    @Environment(\.openURL) private var openURL

    private var state: VisitLocationState { model.displayState }
    // 利用者の操作に答える知らせ（場所の失敗・PIN の知らせ）はすぐ出す。
    private var immediateToast: Copy? { model.overlayToast ?? (model.notice != nil && !offline ? model.notice : nil) }
    // 状態から出る知らせは、一瞬の状態でちらつかないよう、続いたときだけ出し、出したら少しの間は残す。
    private var stateToastCandidate: Copy? {
        chat?.readNotice ?? model.toast(offline: offline, external: externalToast) ?? (model.presenceUpdating ? Copy(ToastTiming.presenceUpdating) : nil)
    }
    @State private var settledToast: Copy?
    @State private var settledAt = Date.distantPast
    private var toast: Copy? { immediateToast ?? settledToast }
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                if pins?.surface != .place {
                    MapBackdrop()
                        .mask(alignment: .bottom) {
                            Rectangle().frame(height: chat?.expanded == true ? max(geometry.size.height, fullHeight) : 0)
                        }
                        .ignoresSafeArea().allowsHitTesting(false)
                        .animation(.easeInOut(duration: 0.35), value: chat?.expanded)
                }
                // 上の端：見出し（ロゴ・スイッチ）の後ろをぼかし、黒の透明度で暗くする。
                ZStack {
                    if pins?.surface != .place {
                        MapBackdrop().mask(LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.5), .init(color: .white.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom))
                    }
                    LinearGradient(colors: [.black.opacity(0.63), .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                }.frame(height: 187).allowsHitTesting(false)
                VStack(spacing: 9) {
                    Button { Task { await pins?.beginCreate() } } label: { Image("map-plus").resizable().scaledToFit().frame(width: 21, height: 21).frame(width: 45, height: 45).glassSurface(.regular.asButton(), in: .circle) }
                        .accessibilityLabel(Copy("txt.pin.create_title").text).accessibilityIdentifier("map.act.create_pin")
                    Button { Task {
                        await model.locate(review: review)
                        if !model.locateFailed, model.notice == nil, let point = model.located {
                            animateFocus(point.mapCoordinate, distance: MapViewport.locateDistance)
                        }
                    } } label: {
                        Image("map-locate").resizable().scaledToFit().frame(width: 17, height: 17).frame(width: 45, height: 45).glassSurface(.regular.asButton(), in: .circle)
                    }.accessibilityIdentifier("map.act.locate_me")
                }.buttonStyle(.plain).opacity(chat?.expanded == true || pins?.surface == .place ? 0 : 1).allowsHitTesting(pins?.surface != .place)
                    .padding(.top, ComponentStyle.homeButton ? max(geometry.safeAreaInsets.top, 20) + 141 : max(geometry.safeAreaInsets.top + 141, 200.81)).padding(.trailing, 15).frame(maxWidth: .infinity, alignment: .trailing)
                // 入力欄の下（キーボードの角の後ろ、キーボードが出入りする間）に地図が見えないよう、
                // いつも入力欄の下端の高さまでチャットの下の色で埋める。キーボードがないときはタブ（不透明）の後ろに隠れる。
                if chat != nil, pins?.surface != .place {
                    ChatBackdrop.base.opacity(0.84).frame(height: chatLift)
                        .frame(maxHeight: .infinity, alignment: .bottom).allowsHitTesting(false)
                }
                if pins?.surface != .place, let bottomBar { bottomBar.frame(maxHeight: .infinity, alignment: .bottom) }
                if let chat, pins?.surface != .place {
                    ChatPanel(model: chat)
                        .frame(height: min(297.323, geometry.size.height - 132))
                        .padding(.bottom, chatLift)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .modifier(OptionalIdentifier(identifier: chat.expanded ? "map.st.chat_expanded" : nil))
                        .modifier(OptionalIdentifier(identifier: chat.keyboard ? "map.st.keyboard" : nil))
                }
                // 見出しはチャットの広げたぼかしより上に置く。
                if pins?.surface != .place {
                    header.padding(.horizontal, 20).padding(.top, TabHeaderStyle.top(safeTop: geometry.safeAreaInsets.top))
                }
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
                if let pins {
                    // 場所選びの間も置いたままにし、sheet を標準の動きで閉じる・出す（消えたり突然出たりしない）。
                    PinOverlay(model: pins, currentLocation: model.located ?? model.visit?.observer?.latestCoordinate)
                    if pins.surface == .place { PinPlacementFooter(model: pins) }
                }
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
                }.font(ComponentStyle.rounded(13)).padding(.horizontal, 15).padding(.top, ComponentStyle.homeButton ? max(geometry.safeAreaInsets.top, 20) + 58 : max(geometry.safeAreaInsets.top + 58, 118))


            }
            .environment(\.mapToast, MapToastAction { model.overlayToast = $0 })
            // 入街は iOS の読み取りの画面だけで進める（入街の sheet は出さない）。
            // 失敗・位置情報の拒否・審査用だけ alert を出し、押して読み取りを始め直す。
            .alert(Text(verbatim: model.entryCopy.text), isPresented: Binding(get: { model.entryAlertVisible }, set: { shown in
                if !shown, model.entryAlertVisible { model.closeEntry() }
            })) {
                if model.entryStatus == "entry.st.location_denied" {
                    Button(Copy("txt.common.open_settings").text) {
                        model.closeEntry()
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }.accessibilityIdentifier("entry.act.open_settings")
                } else if model.entryStatus == "entry.st.review" {
                    Button(Copy("txt.entry.review_enter").text, action: model.startEntry).accessibilityIdentifier("entry.act.review_enter")
                } else {
                    Button(Copy("txt.common.retry").text, action: model.startEntry).accessibilityIdentifier("entry.act.retry")
                }
                Button(Copy("txt.common.cancel").text, role: .cancel, action: model.closeEntry).accessibilityIdentifier("entry.act.close")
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
                .task(id: stateToastCandidate?.key) {
                    let next = stateToastCandidate
                    if let next {
                        // 気配の更新は短いので、待たずにすぐ出す（少なくとも minimumVisible は残る）。
                        if settledToast?.key != next.key && next.key != ToastTiming.presenceUpdating {
                            try? await Task.sleep(for: .seconds(ToastTiming.settle))
                            guard !Task.isCancelled else { return }
                        }
                        settledToast = next; settledAt = .now
                    } else if settledToast != nil {
                        let remaining = ToastTiming.minimumVisible - Date.now.timeIntervalSince(settledAt)
                        if remaining > 0 { try? await Task.sleep(for: .seconds(remaining)) }
                        guard !Task.isCancelled else { return }
                        settledToast = nil
                    }
                }
                .onChange(of: geometry.size.height) { _, height in if chat?.keyboard != true { fullHeight = height } }
                .onChange(of: chat?.keyboard) { _, value in if value == true { chatOwnsKeyboard = true } else if keyboard.height == 0 { chatOwnsKeyboard = false } }
                .onChange(of: keyboard.height) { _, value in if value == 0 { chatOwnsKeyboard = chat?.keyboard == true } }
                .modifier(MapStateIdentifier(identifier: model.load.stateKey))
                .modifier(MapStateIdentifier(identifier: state == .notJoined ? "map.st.not_joined" : nil))
                .modifier(MapStateIdentifier(identifier: state == .observing ? "map.st.observing" : nil))
                .modifier(MapStateIdentifier(identifier: state == .ghost ? "map.st.ghost" : nil))
                .modifier(MapStateIdentifier(identifier: state == .otherDevice ? "map.st.other_device" : nil))
                .modifier(MapStateIdentifier(identifier: offline || toast?.key == "txt.state.offline" ? "map.st.offline" : nil))
                .modifier(MapStateIdentifier(identifier: "map"))
                // 入街は sheet を出さないので、状態は地図の目印で示す（spec/05 §3-8）。
                .modifier(MapStateIdentifier(identifier: model.entryVisible ? "entry" : nil))
                .modifier(MapStateIdentifier(identifier: model.entryVisible && model.entryStatus == "entry.st.reading" ? "entry.st.reading" : nil))
                .modifier(MapStateIdentifier(identifier: model.entryVisible && model.entryStatus == "entry.st.success" ? "entry.st.success" : nil))
                .modifier(MapStateIdentifier(identifier: model.entryVisible && model.entryStatus == "entry.st.nfc_failed" ? "entry.st.nfc_failed" : nil))
                .modifier(MapStateIdentifier(identifier: model.entryVisible && model.entryStatus == "entry.st.network_failed" ? "entry.st.network_failed" : nil))
                .modifier(MapStateIdentifier(identifier: model.entryVisible && model.entryStatus == "entry.st.location_denied" ? "entry.st.location_denied" : nil))
                .modifier(MapStateIdentifier(identifier: model.entryVisible && model.entryStatus == "entry.st.review" ? "entry.st.review" : nil))
                .onChange(of: pins?.selected) { _, value in
                    if let value {
                        var values = model.pins?["pins"].list ?? []
                        values.removeAll { $0["id"] == value.value["id"] }; values.append(value.value)
                        model.pins = .object(["pins": .array(values)])
                    } else { Task { await model.refresh(retry: true) } }
                }
                .onChange(of: pins?.focusRevision, initial: true) { _, _ in
                    if let focus = pins?.focus {
                        // 地図の表示領域の中央より上に置き、sheet のすぐ上を空ける。
                        animateFocus(focus.mapCoordinate, distance: MapViewport.pinDistance)
                    }
                }
                .onChange(of: pins?.surface, initial: true) { _, surface in
                    if surface == .place, let center = pins?.placeCenter {
                        pinLandedAt = .now
                        animateFocus(center.mapCoordinate, distance: MapViewport.pinDistance)
                    }
                    #if DEBUG
                    GestureTrace.shared.record(["surface": surface == .place ? 3 : surface == .edit ? 2 : surface == .detail ? 1 : 0])
                    #endif
                }
                .onChange(of: pins?.mapNotice, initial: true) { _, notice in
                    if pins?.surface == .place { model.overlayToast = notice }
                }
                .onChange(of: pins?.candidate) { _, value in
                    #if DEBUG
                    if let value { GestureTrace.shared.record(["candidateLat": value.latitude, "candidateLon": value.longitude, "canPlace": pins?.canPlace == true ? 1 : 0]) }
                    #endif
                }
                .onChange(of: model.street, initial: true) { old, street in
                    let area = street?["area"].list.compactMap(\.coordinate) ?? []
                    // 覚えた視点が別の街のものなら使わない。
                    if let id = street?["id"].string, let memory = MapViewport.memory, memory.street != id { MapViewport.memory = nil; viewport.forget() }
                    viewport.initialize(area.isEmpty ? street?["stickers"].list.compactMap(\.coordinate) ?? [] : area)
                    if boundary.coordinates.isEmpty || old?["area"] != street?["area"] {
                        boundary.update(area, distance: viewport.current?.distance ?? viewport.position.camera?.distance ?? 600)
                    }
                }
                #if DEBUG
                .overlay(alignment: .topLeading) { GestureTraceReadout() }
                #endif

        }.ignoresSafeArea(.keyboard).preferredColorScheme(.dark)
    }
    private var header: some View {
        HStack(spacing: 14) {
            DenshinLogo(dark: true)
                // 透明な所は、ぼかしに少し暗さを足す。
                .background { MapBackdrop().mask { Image("map-logo").resizable().scaledToFit() } }
                .background { Color.black.opacity(0.28).mask { Image("map-logo").resizable().scaledToFit() } }
                .accessibilityIdentifier("map.logo")
            HStack(spacing: 2) {
                Image("map-count").resizable().scaledToFit().frame(width: 21.5, height: 21.5)
                if let count = model.presence?["count"].number { Text(verbatim: String(Int(count))) }
                else { Text(verbatim: "—").scaleEffect(x: 0.65, y: 1).frame(width: 14).padding(.horizontal, 2).accessibilityIdentifier("map.street_count.st.unknown") }
            }.font(ComponentStyle.rounded(19.55, .semibold)).padding(.horizontal, 10).frame(height: 37)
                .glassSurface(.regular.tint(Color(red: 150/255, green: 79/255, blue: 232/255)), in: .capsule).accessibilityIdentifier("map.street_count")
            Spacer(minLength: 0)
            GhostToggle(state: [.switchingToGhost, .switchingToPublic].contains(state) ? .switching : model.ghost ? .ghost : .public,
                        currentGhost: model.ghost) { value in Task { await model.selectGhost(value) } }
                .accessibilityIdentifier("map.ghost_toggle")
            Toggle(isOn: Binding(get: { model.showsJoined }, set: { _ in model.requestSwitch(review: review) })) { EmptyView() }
                .labelsHidden().tint(.green).fixedSize()
                // 上下左右の余白をそろえる（Figma：72×37、スイッチ 63×28 → 4.5）。
                // iOS のスイッチは配置の幅より右に約 2.2 はみ出して描かれるため、右を足す（シミュレータの画像で測った）。
                .padding(.leading, 4.5).padding(.trailing, 6.7).frame(height: 37).glassSurface(.regular, in: .capsule).disabled(model.entryBusy || state == .exiting)
                .modifier(OptionalIdentifier(identifier: model.entryBusy || state == .exiting ? "map.act.entry_switch.st.working" : nil))
                .modifier(OptionalIdentifier(identifier: !model.entryBusy && state != .exiting && !model.showsJoined ? "map.act.entry_switch.st.off" : nil))
                .modifier(OptionalIdentifier(identifier: !model.entryBusy && model.showsJoined ? "map.act.entry_switch.st.on" : nil))
                .accessibilityIdentifier("map.act.entry_switch")
        }
    }
    private var map: some View {
        MapReader { proxy in
            Map(position: $viewport.position, interactionModes: pinDragging ? [] : .all, selection: $mapSelection) {
                UserAnnotation()
                ForEach(boundary.coordinates.isEmpty ? [] : [boundary.revision], id: \.self) { _ in
                    MapPolyline(coordinates: boundary.coordinates)
                        .stroke(Color(white: 16.0/255).opacity(0.61), style: StrokeStyle(lineWidth: MapBoundary.outerWidth, lineCap: .round, lineJoin: .round))
                        .mapOverlayLevel(level: .aboveLabels)
                    MapPolyline(coordinates: boundary.coordinates)
                        .stroke(.white.opacity(0.25), style: StrokeStyle(lineWidth: MapBoundary.innerWidth, lineCap: .round, lineJoin: .round))
                        .mapOverlayLevel(level: .aboveLabels)
                }
                // 印は MapKit の Annotation に置く。地図と同じ描画で動くので、視点を動かしても遅れない。
                // 指が印に触れていても、地図の2本指の拡大・回転が効く（オーナーの指摘 R30）。
                ForEach(Array((model.street?["stickers"].list ?? []).enumerated()), id: \.offset) { index, sticker in
                    if let coordinate = sticker.coordinate {
                        Annotation("", coordinate: coordinate.mapCoordinate, anchor: .bottom) {
                            StickerPoint()
                                .modifier(MapPressScale(pressed: pressedObject == "sticker:\(index)", anchor: .bottom))
                                .scaleEffect(objectScale, anchor: .bottom)
                                .allowsHitTesting(false)
                        }.annotationTitles(.hidden)
                    }
                }
                // 作成・編集中の PIN。実物と同じ大きさ・同じ位置に、preview の印で出す。
                if let pins, pins.surface == .edit, let place = pins.draft.place {
                    Annotation("", coordinate: place.mapCoordinate, anchor: .bottom) {
                        PinMarker(recruiting: pins.draft.recruiting, photo: pins.photo(pins.draftHost), host: pins.draftHost["name"].string ?? "", bodyText: pins.draft.body, arrived: [], count: 0, capacity: pins.draft.capacityEnabled ? pins.draft.capacity : nil, onSelect: {}, preview: true)
                            .mapPinScale(recruiting: pins.draft.recruiting, scale: objectScale)
                            .allowsHitTesting(false)
                    }.annotationTitles(.hidden)
                }
                ForEach(model.activePins.filter { !isBeingEdited($0) }, id: \.mapPinIdentity) { pin in
                    if let coordinate = pin["place"].coordinate {
                        Annotation("", coordinate: coordinate.mapCoordinate, anchor: .bottom) {
                            PinMarker(recruiting: pin["recruiting"].bool, photo: image(pin["host"].storageImage()), host: pin["host"]["name"].string ?? "",
                                      bodyText: pin["body"].string ?? "", arrived: pin["arrived"].list.map { image($0.storageImage()) },
                                      count: Int(pin["counts"]["arrived"].number ?? 0), capacity: pin["capacity"].number.map(Int.init), onSelect: {
                                          Task { await pins?.open(PinRecord(value: pin)) }
                                      })
                                .onGeometryChange(for: CGSize.self) { $0.size } action: { pinSizes[pin.mapPinIdentity] = $0 }
                                .modifier(MapPressScale(pressed: pressedObject == "pin:" + pin.mapPinIdentity, anchor: .bottom))
                                .mapPinScale(recruiting: pin["recruiting"].bool, scale: objectScale)
                                .allowsHitTesting(false)
                                .accessibilityIdentifier("map.pins")
                        }.annotationTitles(.hidden).tag("pin:" + pin.mapPinIdentity)
                    }
                }
                ForEach(Array(model.groups.enumerated()), id: \.offset) { index, group in
                    if let coordinate = group["center"].coordinate {
                        Annotation("", coordinate: coordinate.mapCoordinate, anchor: .center) {
                            MapPresenceGroup(icons: group["members"].list.map { image($0.storageImage("icon", bucket: "street-icons"), streetIcon: true) }, count: group["members"].list.count,
                                          opacity: model.opacity(group)) { model.presenceTapped(index) }
                                .modifier(MapPressScale(pressed: pressedObject == "presence:\(index)", anchor: .center))
                                .scaleEffect(objectScale)
                                .allowsHitTesting(false)
                                .opacity(model.expanded == index ? 0 : 1)
                                .fixedSize()
                                .accessibilityIdentifier("map.presence_groups")
                        }.annotationTitles(.hidden)
                    }
                }
            }.mapStyle(.standard(elevation: .realistic))
                .onMapCameraChange(frequency: .continuous) { context in
                    objectScale = MapObjectStyle.scale(distance: context.camera.distance)
                    let cameraChanged = viewport.observe(context.camera)
                    if cameraChanged, let id = model.street?["id"].string { MapViewport.memory = (id, context.camera) }
                    #if DEBUG
                    if cameraChanged { GestureTrace.shared.record(["cameraLat": context.camera.centerCoordinate.latitude,
                        "cameraLon": context.camera.centerCoordinate.longitude, "distance": context.camera.distance,
                        "pitch": context.camera.pitch, "heading": context.camera.heading, "boundaryRevision": Double(boundary.revision),
                        "targetPitch": MapViewport.pitch, "targetDistance": viewport.targetDistance]) }
                    if cameraChanged {
                        let vertices = model.street?["area"].list.compactMap(\.coordinate) ?? []
                        if vertices.count >= 4 {
                            let a = vertices[3], b = vertices[0]
                            let point = CLLocationCoordinate2D(latitude: (3*a.latitude+b.latitude)/4, longitude: (3*a.longitude+b.longitude)/4)
                            if let screen = proxy.convert(point, to: .local) {
                                GestureTrace.shared.record(["boundaryX": screen.x, "boundaryY": screen.y])
                            }
                        }
                    }
                    #endif
                    presenceCenters = Dictionary(uniqueKeysWithValues: model.groups.enumerated().compactMap { index, group in
                        guard let point = group["center"].coordinate, let screen = proxy.convert(point.mapCoordinate, to: .local) else { return nil }
                        return (index, screen)
                    })
                }
                .onMapCameraChange(frequency: .onEnd) { context in
                    boundary.update(model.street?["area"].list.compactMap(\.coordinate) ?? [], distance: context.camera.distance)
                    #if DEBUG
                    GestureTrace.shared.record(["boundaryRadius": boundary.cornerRadiusMeters, "settledBoundaryRevision": Double(boundary.revision), "boundaryPoints": Double(boundary.coordinates.count)])
                    #endif
                }
                .onAppear {
                    #if DEBUG
                    GestureTrace.shared.record(["mapAppeared": 1])
                    #endif
                }
                .environment(\.colorScheme, .dark)
                .overlay {
                    if let pins, pins.surface == .place {
                        PinPlacementOverlay(model: pins, proxy: proxy, pitch: viewport.current?.pitch ?? MapViewport.pitch, scale: objectScale,
                                            dragging: $pinDragging, landedAt: $pinLandedAt)
                    }
                }
                .simultaneousGesture(SpatialTapGesture().onEnded { value in
                    guard let pins, pins.surface == .place, !pinDragging,
                          let coordinate = proxy.convert(value.location, from: .local) else { return }
                    pinLandedAt = .now
                    pins.candidate = GeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
                })
                .environment(\.mapTouchDown, model.touchDown)
                // 気配の長押しは、地図の上で押した所に気配があるかで決める（気配は指を取らない）。
                // 触れた瞬間に、触れたものを少し大きくして感触を返す（地図の操作は止めない）。
                .gesture(MapTouch { point in
                    if let point, let object = object(at: point, proxy: proxy) {
                        if pressedObject != object { pressedObject = object; model.touchDown() }
                    } else { pressedObject = nil }
                })
                .gesture(MapLongPress { point in
                    guard model.expanded == nil, let index = presence(at: point, proxy: proxy) else { return }
                    model.presenceLongPressed(index)
                })
                .onChange(of: mapSelection) { _, value in
                    guard let value else { return }
                    mapSelection = nil
                    guard value.hasPrefix("pin:"), let pin = model.activePins.first(where: { "pin:" + $0.mapPinIdentity == value }) else { return }
                    Task { await pins?.open(PinRecord(value: pin)) }
                }
                .onTapGesture { model.backgroundTapped() }.modifier(MapStateIdentifier(identifier: "map.map"))
        }
    }
    // 押した所にある気配（見えている大きさの枠の中）。重なっていれば手前（あとに描くもの）を選ぶ。
    // 押した所にあるもの（PIN → 気配 → ステッカーの順に、見えている大きさの枠で調べる）。
    private func object(at point: CGPoint, proxy: MapProxy) -> String? {
        for pin in model.activePins.filter({ !isBeingEdited($0) }).reversed() {
            guard let coordinate = pin["place"].coordinate, let anchor = proxy.convert(coordinate.mapCoordinate, to: .local),
                  let size = pinSizes[pin.mapPinIdentity] else { continue }
            let width = size.width * objectScale, height = size.height * objectScale
            let bottom = anchor.y + (pin["recruiting"].bool ? MapPinGeometry.contactInset * objectScale : 0)
            if CGRect(x: anchor.x - width / 2, y: bottom - height, width: width, height: height).contains(point) { return "pin:" + pin.mapPinIdentity }
        }
        if let index = presence(at: point, proxy: proxy) { return "presence:\(index)" }
        for (index, sticker) in (model.street?["stickers"].list ?? []).enumerated() {
            guard let coordinate = sticker.coordinate, let anchor = proxy.convert(coordinate.mapCoordinate, to: .local) else { continue }
            let width = StickerPoint.size.width * objectScale, height = StickerPoint.size.height * objectScale
            if CGRect(x: anchor.x - width / 2, y: anchor.y - height, width: width, height: height).contains(point) { return "sticker:\(index)" }
        }
        return nil
    }
    private func presence(at point: CGPoint, proxy: MapProxy) -> Int? {
        model.groups.indices.reversed().first { index in
            guard let coordinate = model.groups[index]["center"].coordinate,
                  let center = proxy.convert(coordinate.mapCoordinate, to: .local) else { return false }
            let size = PresenceStackGeometry.size(count: model.groups[index]["members"].list.count)
            let rect = CGRect(x: center.x - size.width * objectScale / 2, y: center.y - size.height * objectScale / 2,
                              width: size.width * objectScale, height: size.height * objectScale)
            return rect.contains(point)
        }
    }
    // 指で動かしたあとの視点は「利用者が動かした」状態で、そこからの最初の移動はアニメーションしない。
    // いまの視点をアニメーションなしで置き直してから動かす。地図を開いて最初の移動は、sheet の初めての表示で
    // 描画が詰まり動きが飛ばされるため、少し待ってから動かす（1回目のタップから動く）。
    private func animateFocus(_ point: CLLocationCoordinate2D, distance: Double) {
        let first = !focusedOnce
        focusedOnce = true
        let reset = viewport.position.positionedByUser || viewport.position.camera == nil
        if reset, let current = viewport.current {
            var transaction = Transaction(); transaction.disablesAnimations = true
            withTransaction(transaction) { viewport.position = .camera(current) }
        }
        guard reset || first else {
            withAnimation(MapViewport.focusAnimation) { viewport.focus(point, distance: distance) }
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(first ? 250 : 30))
            withAnimation(MapViewport.focusAnimation) { viewport.focus(point, distance: distance) }
        }
    }
    // 編集中・場所を選び直している間は、元の PIN を地図に出さない（preview と重ねない）。
    private func isBeingEdited(_ pin: JSONValue) -> Bool {
        guard let pins, pins.surface == .edit || pins.surface == .place, let original = pins.draft.original else { return false }
        return pin["id"] == original.value["id"]
    }
    private func image(_ path: StorageImage?, streetIcon: Bool = false) -> Image {
        if let path, let value = model.images[path] { return Image(uiImage: value) }
        return streetIcon ? DefaultStreetIcon.image : Image(uiImage: UIImage())
    }
}

enum ToastTiming {
    // この長さ続いた状態だけを知らせる。
    static let settle: TimeInterval = 0.6
    // 出した知らせは、少なくともこの長さ残す（読めるように）。
    static let minimumVisible: TimeInterval = 2.0
    static let presenceUpdating = "txt.map.presence_updating"
}

@MainActor @Observable final class LiveMapModels {
    var model: MapPresentation?
    var chat: ChatPresentation?
}

struct LiveMapScreen: View {
    let session: AppSession
    @Binding var selection: MemberTab
    let hasNotifications: Bool
    var pins: PinPresentation?
    var bottomBar: AnyView
    var replaceImage: () -> Void = {}
    // 地図と会話の中身はタブの入れ物が持ち続ける。タブを移るたびに作り直すと、最初の一瞬が読み込み中になり、
    // 滑る動きと PIN の sheet が地図の後から出てしまう（オーナーの指示 2026-12-08）。
    var models: LiveMapModels
    private var model: MapPresentation? {
        get { models.model }
        nonmutating set { models.model = newValue }
    }
    private var chat: ChatPresentation? {
        get { models.chat }
        nonmutating set { models.chat = newValue }
    }
    @Environment(\.scenePhase) private var phase
    var body: some View {
        Group {
            if let model {
                MapScreen(model: model, chat: chat, pins: pins, review: session.router.account?.review == true,
                          hiddenImages: !(session.router.account?.hiddenImages.isEmpty ?? true), replaceImage: replaceImage,
                          externalToast: session.push?.mapToastKey, offline: session.signals.offline,
                          bottomBar: bottomBar)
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

    static func path(_ points: [CGPoint], scale: CGFloat = 1) -> Path {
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
    static func samples(_ points: [CGPoint]) -> [CGPoint] {
        var result: [CGPoint] = []
        var current = CGPoint.zero
        var start = CGPoint.zero
        path(points).cgPath.applyWithBlock { pointer in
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
    // 遠くから見たとき最小 0.4、近いとき最大 1（オーナーの指示 2026-12-08。前は 0.55〜1.45）。
    static let minimum: CGFloat = 0.4
    static let maximum: CGFloat = 1
    static let referenceDistance = 2000.0
    static let steepness = 1.4
    static let pressedScale: CGFloat = 1.08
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
// 地図に指が触れている間、その所を返す（離した・動かしたら nil）。地図の移動・拡大とは同時に動く。
struct MapTouch: UIGestureRecognizerRepresentable {
    let action: (CGPoint?) -> Void
    func makeCoordinator(converter: CoordinateSpaceConverter) -> MapLongPress.Coordinator { MapLongPress.Coordinator() }
    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesBegan = false
        recognizer.delegate = context.coordinator
        return recognizer
    }
    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began: context.coordinator.start = context.converter.localLocation; action(context.converter.localLocation)
        case .changed:
            let point = context.converter.localLocation, start = context.coordinator.start ?? point
            // 地図を指で動かし始めたら、押した見え方をやめる。
            if hypot(point.x - start.x, point.y - start.y) > 10 || recognizer.numberOfTouches > 1 { action(nil) }
        default: context.coordinator.start = nil; action(nil)
        }
    }
}
struct MapPressScale: ViewModifier {
    let pressed: Bool
    let anchor: UnitPoint
    func body(content: Content) -> some View {
        content.scaleEffect(pressed ? MapObjectStyle.pressedScale : 1, anchor: anchor)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: pressed)
    }
}
// 地図の上の長押し（押した所を返す）。地図の移動・拡大とは同時に動く。
struct MapLongPress: UIGestureRecognizerRepresentable {
    let action: (CGPoint) -> Void
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }
    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.5
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = context.coordinator
        return recognizer
    }
    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        if recognizer.state == .began { action(context.converter.localLocation) }
    }
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var start: CGPoint?
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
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
    static let size = CGSize(width: 28, height: 37.8)
    var body: some View {
        ZStack(alignment: .top) {
            Color.clear.glassSurface(.regular, in: StickerOutline())
            Image("map-sticker-glyph").resizable().scaledToFit().frame(width: 7.871, height: 12.32)
                .frame(width: 22.4, height: 22.4).background(.black.opacity(0.27), in: .circle).padding(.top, 2.8)
        }.frame(width: Self.size.width, height: Self.size.height)
    }
}
// Figma の28pt円と下端の尾からなる印。材質は native Liquid Glass。
private struct StickerOutline: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        // 下の先は尖らせず、小さく丸める（Figma のログインスポットの印）。
        p.move(to: CGPoint(x: r.midX - 1.9, y: r.maxY - 1.6))
        p.addCurve(to: CGPoint(x: 0, y: 14), control1: CGPoint(x: 10, y: 28), control2: CGPoint(x: 0, y: 25))
        p.addArc(center: CGPoint(x: 14, y: 14), radius: 14, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addCurve(to: CGPoint(x: r.midX + 1.9, y: r.maxY - 1.6), control1: CGPoint(x: 28, y: 25), control2: CGPoint(x: 18, y: 28))
        p.addCurve(to: CGPoint(x: r.midX - 1.9, y: r.maxY - 1.6), control1: CGPoint(x: r.midX + 1.9, y: r.maxY + 0.6), control2: CGPoint(x: r.midX - 1.9, y: r.maxY + 0.6))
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
    // 長押しで広げた写真は、前の 46 の 1.75 倍（オーナーの指示 2026-12-08）。
    static let side: CGFloat = 46 * 1.75
    static let spacing: CGFloat = 11 * 1.75
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.clear.contentShape(.rect).onTapGesture { model.backgroundTapped() }
                ScrollView(.horizontal) {
                    HStack(spacing: unfolded ? Self.spacing : -Self.side * 0.76) {
                        ForEach(Array(members.enumerated()), id: \.offset) { _, member in
                            if MapPresentation.reportable(member) {
                                Menu {
                                    Button(role: .destructive) { safety?.openReport(.icon(member)) } label: { CopyText(Copy("txt.report.report")) }
                                        .accessibilityIdentifier("map.presence_icons.row.act.report")
                                } label: { PresenceIcon(image: image(member.storageImage("icon", bucket: "street-icons")), side: ExpandedPresence.side) }
                                    .accessibilityIdentifier("map.presence_icons.row")
                            } else {
                                PresenceIcon(image: image(member.storageImage("icon", bucket: "street-icons")), side: ExpandedPresence.side).accessibilityIdentifier("map.presence_icons.row")
                            }
                        }
                    }.padding(.vertical, 6)
                }.scrollIndicators(.hidden).fixedSize(horizontal: false, vertical: true)
                    .frame(width: min(CGFloat(members.count) * (Self.side + Self.spacing) - Self.spacing, geometry.size.width - 32))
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
