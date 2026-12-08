import SwiftUI
import MapKit

// yumegaoka: 接地位置を保持して指の移動量を加える。座標への変換は離した時。
enum PinPlacementMotion {
    static let fallHeight = 64.0
    static let fallDuration = 0.46
    static let ringDuration = 0.22
    static let rotationDuration = 2.4
    static let previewOpacity = 0.55
    // 長押しで持ち上げている間：少し大きく、少し薄く。
    static let liftScale = 1.15
    static let liftOpacity = 0.6
    static let liftDuration = 0.18
}

struct PinPlacementOverlay: View {
    @Bindable var model: PinPresentation
    let proxy: MapProxy
    let pitch: Double
    var scale: CGFloat = 1
    @Binding var dragging: Bool
    @Binding var landedAt: Date
    @State private var origin: CGPoint?
    @State private var translation = CGSize.zero
    // 最初のタップでは PIN の初めての描画に時間がかかり、降りる動きが飛ばされる。描画が済んでから動きを始める。
    @State private var armed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { _ in
            if let candidate = model.candidate,
               let projected = proxy.convert(candidate.mapCoordinate, to: .local) {
                let ground = CGPoint(x: (origin ?? projected).x + translation.width,
                                     y: (origin ?? projected).y + translation.height)
                TimelineView(.animation(paused: reduceMotion)) { context in
                    let elapsed = armed ? max(0, context.date.timeIntervalSince(landedAt)) : 0
                    let progress = reduceMotion || dragging ? 1 : min(1, elapsed / PinPlacementMotion.fallDuration)
                    let ringProgress = reduceMotion ? 1 : min(1, elapsed / PinPlacementMotion.ringDuration)
                    ZStack {
                        Circle().fill(.ultraThinMaterial).frame(width: 44, height: 44)
                        Circle().fill(.white.opacity(0.13))
                            .overlay { Circle().stroke(.white.opacity(0.6), lineWidth: 4.5) }.frame(width: 44, height: 44)
                        Circle().stroke(.white.opacity(0.22), style: StrokeStyle(lineWidth: 5.5, lineCap: .round, dash: [34, 20.978]))
                            .frame(width: 70, height: 70)
                            .rotationEffect(.degrees(reduceMotion ? 0 : elapsed / PinPlacementMotion.rotationDuration * 360))
                    }.frame(width: 80, height: 65)
                        .scaleEffect(x: 1, y: max(0.2, cos(pitch * .pi / 180)))
                        .scaleEffect(dragging ? 1.5 : 1.8 - 0.8 * ringProgress)
                        .opacity(dragging ? 0.55 : 0.2 + 0.8 * ringProgress)
                        .position(x: ground.x, y: ground.y + 16)
                    // 実物の PIN と同じ大きさ・同じ接地点。リングは別に置く（PIN の位置はリングに合わせない）。
                    // 上から降りるときは、透明から現れる。
                    PinMarker(recruiting: model.draft.recruiting, photo: model.photo(model.draftHost),
                              host: model.draftHost["name"].string ?? "", bodyText: model.draft.body,
                              arrived: [], count: 0, capacity: model.draft.capacityEnabled ? model.draft.capacity : nil, onSelect: {}, preview: true)
                        .accessibilityIdentifier("pin_edit.preview")
                        .scaleEffect(dragging ? PinPlacementMotion.liftScale : 1, anchor: .bottom)
                        .opacity((dragging ? PinPlacementMotion.liftOpacity : 1) * progress)
                        .animation(.easeOut(duration: PinPlacementMotion.liftDuration), value: dragging)
                        .mapPinPosition(ground, recruiting: model.draft.recruiting, scale: scale,
                                        lift: PinPlacementMotion.fallHeight * pow(1 - progress, 3))
                }.allowsHitTesting(false)
                .task {
                    guard !armed else { return }
                    try? await Task.sleep(for: .milliseconds(80))
                    landedAt = .now; armed = true
                }
                .onDisappear { armed = false }
                PlacementTouchSurface { delta, phase in
                    if phase == .began { origin = projected; dragging = true }
                    if phase == .began || phase == .changed { translation = delta }
                    let point = CGPoint(x: (origin ?? projected).x + delta.width,
                                        y: (origin ?? projected).y + delta.height)
                    #if DEBUG
                    GestureTrace.shared.record(["pinDrag": phase == .ended || phase == .cancelled ? 0 : 1,
                                                "pinX": point.x, "pinY": point.y,
                                                "dx": delta.width, "dy": delta.height])
                    #endif
                    if phase == .ended {
                        if let coordinate = proxy.convert(point, from: .local) {
                            model.candidate = GeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
                        }
                        landedAt = .now
                    }
                    if phase == .ended || phase == .cancelled {
                        origin = nil; translation = .zero; dragging = false
                    }
                }
                // 触る面は PIN の見た目全体（素材と吹き出し）より一回り大きく。地図の縮尺に合わせる。
                .frame(width: max(120, 140 * scale), height: max(150, 190 * scale))
                .position(x: ground.x, y: ground.y + 24 - max(150, 190 * scale) / 2)
                .accessibilityIdentifier("pin_place.drag_handle")
            }
        }
    }
}

private struct PlacementTouchSurface: UIViewRepresentable {
    let moved: (CGSize, UIGestureRecognizer.State) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(moved: moved) }
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isAccessibilityElement = true
        view.accessibilityLabel = Copy("txt.pin.place_guide").text
        // RNのonPanResponderGrantと同様、触れた時からPINが占有。地図のpanへ渡さない。
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.move(_:)))
        hold.minimumPressDuration = 0
        hold.allowableMovement = .greatestFiniteMagnitude
        view.addGestureRecognizer(hold)
        return view
    }
    func updateUIView(_ view: UIView, context: Context) { context.coordinator.moved = moved }
    final class Coordinator: NSObject {
        var moved: (CGSize, UIGestureRecognizer.State) -> Void
        private var start = CGPoint.zero
        init(moved: @escaping (CGSize, UIGestureRecognizer.State) -> Void) { self.moved = moved }
        @objc func move(_ gesture: UILongPressGestureRecognizer) {
            let point = gesture.location(in: gesture.view?.window)
            if gesture.state == .began { start = point }
            moved(CGSize(width: point.x-start.x, height: point.y-start.y), gesture.state)
        }
    }
}

struct PinPlacementFooter: View {
    @Bindable var model: PinPresentation
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image("pin-place-brand").frame(width: 147, height: 22).opacity(0.4)
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.bottom, 10)
            CopyText(Copy("txt.pin.place_guide")).font(ComponentStyle.rounded(18, .semibold))
                .foregroundStyle(.white.opacity(0.53)).accessibilityIdentifier("pin_place.guide")
            Button(action: model.finishPlace) {
                CopyText(Copy("txt.common.done")).font(ComponentStyle.rounded(18, .semibold))
                    .frame(maxWidth: .infinity).padding(.vertical, 6).contentShape(.rect)
            }.buttonStyle(.glass).buttonBorderShape(.capsule)
                .disabled(!model.canPlace).accessibilityIdentifier("pin_place.act.done")
        }.padding(.horizontal, 26).padding(.bottom, 18).padding(.top, 150)
            .background { Image("pin-place-shade").resizable().frame(height: 324).frame(maxHeight: .infinity, alignment: .bottom).allowsHitTesting(false) }
            .frame(maxHeight: .infinity, alignment: .bottom)
    }
}
