import SwiftUI
import UIKit

// スクロールのcontentSizeに依存しない背景。標準materialを段階的なmaskで地図へなじませる。
struct ChatBackdrop: View {
    var expanded = false
    // 下の色。キーボードの角の後ろもこの色で埋める。
    static let base = Color(red: 22/255, green: 21/255, blue: 21/255)
    // 上から下へ、ゆっくり暗くする。暗くなりきるのは下のほう。
    static let shade: [Gradient.Stop] = [
        .init(color: base.opacity(0), location: 0),
        .init(color: base.opacity(0.12), location: 0.3),
        .init(color: base.opacity(0.38), location: 0.55),
        .init(color: base.opacity(0.66), location: 0.78),
        .init(color: base.opacity(0.84), location: 1)
    ]
    var body: some View {
        GeometryReader { geometry in
            // 広げたときのぼかしは画面の一番上まで。
            let height = max(geometry.size.height, geometry.frame(in: .global).maxY)
            ZStack(alignment: .bottom) {
                // 展開用のmaterialも固定サイズ。内容ではなくmask/opacityだけが変わる。
                Rectangle().fill(.ultraThinMaterial)
                    .frame(height: height)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white, location: min(1, ChatLayout.fade / height))], startPoint: .top, endPoint: .bottom))
                    .opacity(expanded ? 1 : 0)
                    .animation(.easeInOut(duration: ChatLayout.revealDuration), value: expanded)
                Rectangle().fill(.ultraThinMaterial)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white.opacity(0.6), location: 0.45), .init(color: .white, location: 0.8)], startPoint: .top, endPoint: .bottom))
                    .overlay { LinearGradient(stops: Self.shade, startPoint: .top, endPoint: .bottom) }
                    .frame(height: geometry.size.height)
            }.frame(height: geometry.size.height, alignment: .bottom)
        }.allowsHitTesting(false)
    }
}

// キーボードの高さ（画面の下端から）。キーボードと同じ動きで変える。
@MainActor @Observable final class KeyboardInset {
    static let shared = KeyboardInset()
    var height: CGFloat = 0
    // iOS 26 のキーボードは、知らせてくる枠の上端が見た目の上端より約 35 上にある（シミュレータの画像で測った）。
    // iOS 18〜25 のキーボードにはこのずれがない（iPhone SE・iOS 18 で入力欄がキーボードに隠れていた）。
    static var frameAboveVisible: CGFloat { if #available(iOS 26.0, *) { 35 } else { 0 } }
    // 見た目のキーボードの上端までの高さ（画面の下端から）。
    var visibleHeight: CGFloat { max(0, height - Self.frameAboveVisible) }
    private init() {
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { note in
            let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect) ?? .zero
            let duration = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
            MainActor.assumeIsolated { KeyboardInset.shared.set(frame: frame, duration: duration) }
        }
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { note in
            let duration = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
            MainActor.assumeIsolated { KeyboardInset.shared.set(frame: .zero, duration: duration) }
        }
    }
    private func set(frame: CGRect, duration: Double) {
        let screen = UIScreen.main.bounds.height
        let next = frame.isEmpty || frame.minY >= screen ? 0 : max(0, screen - frame.minY)
        guard abs(next - height) > 0.5 else { return }
        // iOS のキーボードの動き（ばね）に近い曲線。
        withAnimation(duration > 0 ? .interpolatingSpring(mass: 3, stiffness: 1000, damping: 500) : nil) { height = next }
    }
}

// 入力欄以外のtapを観測するだけ。地図・投稿・ボタンの操作を奪わない。
struct ChatOutsideTap: UIViewRepresentable {
    let active: Bool
    let dismiss: () -> Void
    func makeUIView(context: Context) -> Observer { Observer() }
    func updateUIView(_ view: Observer, context: Context) { view.active = active; view.dismiss = dismiss }
    static func dismantleUIView(_ view: Observer, coordinator: ()) { view.detach() }
    final class Observer: UIView, UIGestureRecognizerDelegate {
        var active = false
        var dismiss: (() -> Void)?
        private weak var attachedWindow: UIWindow?
        private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        override func didMoveToWindow() {
            super.didMoveToWindow()
            detach()
            guard let window else { return }
            tap.cancelsTouchesInView = false; tap.delegate = self
            window.addGestureRecognizer(tap); attachedWindow = window
        }
        func detach() { attachedWindow?.removeGestureRecognizer(tap); attachedWindow = nil }
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard active, let window else { return false }
            let point = touch.location(in: window)
            // キーボードは別window。入力中のキーを外tapと扱わない。
            guard touch.view?.window === window else { return false }
            return !convert(bounds, to: window).contains(point)
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
        @objc private func tapped() { if tap.state == .ended { dismiss?() } }
    }
}
