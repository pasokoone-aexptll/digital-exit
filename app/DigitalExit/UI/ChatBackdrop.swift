import SwiftUI
import UIKit

// スクロールのcontentSizeに依存しない背景。標準materialを段階的なmaskで地図へなじませる。
struct ChatBackdrop: View {
    var expanded = false
    var body: some View {
        GeometryReader { geometry in
            let height = max(geometry.size.height, geometry.frame(in: .global).maxY - ChatLayout.topClearance)
            ZStack(alignment: .bottom) {
                // 展開用のmaterialも固定サイズ。内容ではなくmask/opacityだけが変わる。
                Rectangle().fill(.ultraThinMaterial)
                    .frame(height: height)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white, location: min(1, ChatLayout.fade / height))], startPoint: .top, endPoint: .bottom))
                    .opacity(expanded ? 1 : 0)
                    .animation(.easeInOut(duration: ChatLayout.revealDuration), value: expanded)
                Rectangle().fill(.ultraThinMaterial)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white, location: 0.58)], startPoint: .top, endPoint: .bottom))
                    .overlay {
                        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: Color(red: 22/255, green: 21/255, blue: 21/255), location: 0.57995)], startPoint: .top, endPoint: .bottom)
                    }.frame(height: geometry.size.height)
            }.frame(height: geometry.size.height, alignment: .bottom)
        }.allowsHitTesting(false)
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
