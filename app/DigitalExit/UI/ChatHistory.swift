import SwiftUI
import UIKit

// yumegaoka chatGeometry / StreetChat / ChatFade。行の見た目と余白は既存のまま。
enum ChatLayout {
    static let topClearance: CGFloat = 132
    static let expandedFraction: CGFloat = 0.74
    static let revealDuration: TimeInterval = 0.240
    static let fade: CGFloat = 40
    static let latestTolerance: CGFloat = 48
    static let rowSpacing: CGFloat = 4.874
    static let leading: CGFloat = 16.619
    static let trailing: CGFloat = 19.552
    static let inputFont: CGFloat = 15.64
    // 指を動かし始めた速さがこれより速ければ「シュッ」。広げずに、小さいまま慣性でスクロールする。
    static let flickVelocity: CGFloat = 800
    static let hitMargin: CGFloat = 10
    // 触ってからこの時間、速く動いていなければ、ゆっくりの操作として広げる。
    static let expandDelay: CFTimeInterval = 0.1
    // 離したときにこの速さ（pt/ms）より速ければ、慣性に任せる。
    static let releaseFlick: CGFloat = 0.35
}

struct ChatHistory: UIViewControllerRepresentable {
    @Bindable var model: ChatPresentation
    let footerHeight: CGFloat
    var hitRegions: ([CGRect]) -> Void
    @Environment(\.safety) private var safety

    func makeUIViewController(context: Context) -> HistoryController { HistoryController(model: model) }
    func updateUIViewController(_ controller: HistoryController, context: Context) {
        controller.footerHeight = footerHeight
        controller.onHitRegions = hitRegions
        controller.update(model.messages, empty: model.showsEmpty, loading: model.load.stateKey == "st.loading", failed: model.load.stateKey == "st.error", row: { message in
            AnyView(ChatRow(message: message, model: model).environment(\.safety, safety))
        })
    }

    final class Surface: UIView {
        let clip = UIView()
        let scroll = UIScrollView()
        var regions: [CGRect] = []
        var revealed: CGFloat = 0
        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear; clipsToBounds = false
            clip.backgroundColor = .clear; clip.clipsToBounds = true
            addSubview(clip); clip.addSubview(scroll)
            // 上へスクロールで前を読む（map.chat.act.load_older）。
            scroll.accessibilityIdentifier = "map.chat.act.load_older"
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            // UIScrollViewがpanを認識する前に余白を除外。下の地図へ渡す。
            let visible = CGRect(x: 0, y: bounds.height - revealed, width: bounds.width, height: revealed)
            guard visible.contains(point) else { return nil }
            let local = scroll.convert(point, from: self)
            guard regions.contains(where: { $0.contains(local) }) else { return nil }
            return scroll.hitTest(local, with: event)
        }
    }

    @MainActor final class HistoryController: UIViewController, UIScrollViewDelegate {
        let model: ChatPresentation
        let surface = Surface()
        let mask = CAGradientLayer()
        private var hosts: [String: UIHostingController<AnyView>] = [:]
        private var orderedIDs: [String] = []
        private var rows: [ChatMessage] = []
        private var status: UIHostingController<AnyView>?
        private var sizes: [String: CGRect] = [:]
        private var actualRegions: [String: [CGRect]] = [:]
        private var oldSize = CGSize.zero
        private var rowsChanged = false
        private var initialized = false
        private var revision: UUID
        private var oldReveal: CGFloat = 0
        private var applying = false
        private var jumping = false
        private var fingerRow: String?
        private var flicking = false
        private var dragStartedAt: CFTimeInterval = 0
        private var expandPending = false
        private var appearedAt: CFTimeInterval = 0
        private var hadRows = false
        private var displayLink: CADisplayLink?
        private var samplingUntil: CFTimeInterval = 0
        var footerHeight: CGFloat = 72
        var onHitRegions: (([CGRect]) -> Void)?
        private var publishedRegions: [CGRect] = []
        private var publishedAuthors: Set<String> = []
        init(model: ChatPresentation) { self.model = model; revision = model.jumpRevision; super.init(nibName: nil, bundle: nil) }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        override func loadView() {
            view = surface
            let scroll = surface.scroll
            scroll.backgroundColor = .clear
            scroll.delegate = self
            scroll.contentInsetAdjustmentBehavior = .never
            scroll.showsVerticalScrollIndicator = false
            scroll.alwaysBounceVertical = true
            scroll.bounces = false
            scroll.keyboardDismissMode = .onDrag
            mask.colors = [UIColor.clear.cgColor, UIColor.clear.cgColor, UIColor.white.cgColor, UIColor.white.cgColor]
            surface.clip.layer.mask = mask
        }
        func update(_ messages: [ChatMessage], empty: Bool, loading: Bool, failed: Bool, row: (ChatMessage) -> AnyView) {
            loadViewIfNeeded()
            let ids = messages.map(\.id)
            if messages != rows {
                rowsChanged = true
                let removed = Set(orderedIDs).subtracting(ids)
                for id in removed {
                    actualRegions.removeValue(forKey: id)
                    if let host = hosts.removeValue(forKey: id) { host.willMove(toParent: nil); host.view.removeFromSuperview(); host.removeFromParent() }
                }
                for message in messages {
                    let content = AnyView(row(message).onPreferenceChange(ChatRowRegionsKey.self) { [weak self] regions in
                        Task { @MainActor in self?.setRowRegions(message.id, regions: regions) }
                    })
                    if let host = hosts[message.id] {
                        if rows.first(where: { $0.id == message.id }) != message { host.rootView = content }
                    } else {
                        let host = UIHostingController(rootView: content)
                        host.view.backgroundColor = .clear
                        addChild(host); surface.scroll.addSubview(host.view); host.didMove(toParent: self)
                        hosts[message.id] = host
                    }
                }
                rows = messages; orderedIDs = ids
            }
            if messages.isEmpty {
                let content: AnyView = empty ? AnyView(ChatEmptyRow().accessibilityIdentifier("map.chat.st.empty")) : loading ? AnyView(ProgressView().frame(maxWidth: .infinity)) : failed ? AnyView(ChatStatus(copy: Copy("txt.common.failed"))) : AnyView(EmptyView())
                if let status { status.rootView = content }
                else {
                    let host = UIHostingController(rootView: content); host.view.backgroundColor = .clear
                    addChild(host); surface.scroll.addSubview(host.view); host.didMove(toParent: self); status = host
                }
            } else if let status {
                status.willMove(toParent: nil); status.view.removeFromSuperview(); status.removeFromParent(); self.status = nil
            }
            view.setNeedsLayout()
        }
        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            guard view.bounds.width > 0, view.bounds.height > 0, let window = view.window else { return }
            applying = true
            defer { applying = false }
            let scroll = surface.scroll
            // viewportは拡大開始/終了で変えない。下端固定、上側をmaskで開ける。
            let viewport = max(view.bounds.height, window.bounds.height * ChatLayout.expandedFraction - footerHeight)
            let before = scroll.contentOffset.y
            let anchor = orderedIDs.first { (sizes[$0]?.maxY ?? 0) > before }
            let anchorY = anchor.flatMap { sizes[$0]?.minY }
            surface.clip.frame = CGRect(x: 0, y: view.bounds.height - viewport, width: view.bounds.width, height: viewport)
            scroll.frame = surface.clip.bounds
            let width = max(1, view.bounds.width - ChatLayout.leading - ChatLayout.trailing)
            let heights = orderedIDs.map { id in
                if !rowsChanged, oldSize.width == view.bounds.width, let height = sizes[id]?.height { return height }
                return hosts[id]!.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
            }
            let statusHeight = status?.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height ?? 0
            let total = heights.reduce(0, +) + CGFloat(max(0, heights.count - 1)) * ChatLayout.rowSpacing + statusHeight
            var y = max(viewport - view.bounds.height, viewport - total)
            var newSizes: [String: CGRect] = [:]
            for (index, id) in orderedIDs.enumerated() {
                let frame = CGRect(x: ChatLayout.leading, y: y, width: width, height: heights[index])
                hosts[id]?.view.frame = frame; newSizes[id] = frame
                y = frame.maxY + (index < orderedIDs.count - 1 ? ChatLayout.rowSpacing : 0)
            }
            status?.view.frame = CGRect(x: ChatLayout.leading, y: y, width: width, height: statusHeight)
            scroll.contentSize = CGSize(width: view.bounds.width, height: max(viewport, y + statusHeight))
            if !initialized {
                scroll.contentOffset.y = max(0, scroll.contentSize.height - viewport); initialized = true
            } else if model.readingHistory, let anchor, let anchorY, let nextY = newSizes[anchor]?.minY {
                // 前ページ追加でも、同じ投稿の画面上の位置を保つ。
                scroll.contentOffset.y = max(0, before + nextY - anchorY + oldSize.height - viewport)
            } else if !scroll.isDragging && !scroll.isDecelerating && !jumping && revision == model.jumpRevision && (rowsChanged || oldSize != scroll.bounds.size) {
                scroll.contentOffset.y = max(0, scroll.contentSize.height - viewport)
            }
            rowsChanged = false
            sizes = newSizes; updateSurfaceRegions(); oldSize = scroll.bounds.size
            let globalBottom = surface.convert(CGPoint(x: 0, y: view.bounds.height), to: window).y
            let reveal = model.historyDragging ? min(viewport, max(view.bounds.height, globalBottom - ChatLayout.topClearance)) : view.bounds.height
            setReveal(reveal, viewport: viewport)
            if revision != model.jumpRevision {
                revision = model.jumpRevision
                let target = CGPoint(x: 0, y: max(0, scroll.contentSize.height - viewport))
                // 地図を開いた直後・最初の読み込みは、はじめから最新の位置に置く（スクロールして見せない）。
                let settling = !hadRows || CACurrentMediaTime() - appearedAt < 1.5
                if settling { scroll.setContentOffset(target, animated: false) }
                else {
                    jumping = abs(target.y - scroll.contentOffset.y) > 0.5
                    if jumping { scroll.setContentOffset(target, animated: true) }
                }
                sampleForMotion()
            }
            if !rows.isEmpty { hadRows = true }
            publishHitRegions()
            publishVisibleAuthors()
            record()
        }
        private func setRowRegions(_ id: String, regions: [CGRect]) {
            guard actualRegions[id] != regions else { return }
            actualRegions[id] = regions; updateSurfaceRegions(); publishHitRegions()
        }
        private func updateSurfaceRegions() {
            surface.regions = orderedIDs.flatMap { id -> [CGRect] in
                guard let frame = sizes[id] else { return [] }
                return (actualRegions[id] ?? []).map { $0.offsetBy(dx: frame.minX, dy: frame.minY) }
            }
        }
        private func publishVisibleAuthors() {
            let scroll = surface.scroll
            let visible = CGRect(x: 0, y: scroll.contentOffset.y + scroll.bounds.height - surface.revealed, width: scroll.bounds.width, height: surface.revealed)
            let authors = Set(rows.filter { sizes[$0.id]?.intersects(visible) == true }.compactMap { $0.author["id"].string })
            guard authors != publishedAuthors else { return }; publishedAuthors = authors
            Task { @MainActor [weak self] in self?.model.visibleAuthors = authors }
        }
        private func publishHitRegions() {
            let regions = surface.regions.map { surface.convert($0, from: surface.scroll).intersection(surface.bounds) }.filter { !$0.isNull && !$0.isEmpty }
            guard regions != publishedRegions else { return }; publishedRegions = regions
            Task { @MainActor [weak self] in self?.onHitRegions?(regions) }
        }
        private func setReveal(_ reveal: CGFloat, viewport: CGFloat) {
            let top = max(0, viewport - reveal)
            let locations: [NSNumber] = [0, NSNumber(value: Double(top / viewport)), NSNumber(value: Double(min(viewport, top + ChatLayout.fade) / viewport)), 1]
            let previous = mask.presentation()?.locations ?? mask.locations
            CATransaction.begin(); CATransaction.setDisableActions(true)
            mask.frame = surface.clip.bounds; mask.locations = locations
            CATransaction.commit()
            if oldReveal > 0, abs(oldReveal - reveal) > 0.5, let previous {
                let animation = CABasicAnimation(keyPath: "locations")
                animation.fromValue = previous; animation.toValue = locations; animation.duration = ChatLayout.revealDuration
                animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                mask.add(animation, forKey: "reveal"); sampleForMotion()
            }
            oldReveal = reveal; surface.revealed = reveal
        }
        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            jumping = false
            #if DEBUG
            if GestureTrace.shared.enabled {
                let point = scrollView.panGestureRecognizer.location(in: scrollView)
                // 行間から始まったときも、新着の前後で同じ行を測る。
                fingerRow = orderedIDs.first { sizes[$0]?.contains(point) == true }
                    ?? orderedIDs.first { (sizes[$0]?.maxY ?? -.infinity) >= point.y }
                    ?? orderedIDs.last
            }
            #endif
            // 速さは動き出しでは小さく出るので、広げるかどうかは少し待って決める。
            flicking = false; expandPending = !model.historyDragging; dragStartedAt = CACurrentMediaTime()
            record()
            model.scrollStarted(expand: model.historyDragging); model.keyboard = false
            view.setNeedsLayout(); view.layoutIfNeeded(); sampleForMotion()
        }
        private func decideExpand(_ scrollView: UIScrollView) {
            guard expandPending, scrollView.isTracking else { return }
            let speed = abs(scrollView.panGestureRecognizer.velocity(in: scrollView).y)
            if speed > ChatLayout.flickVelocity { expandPending = false; flicking = true; return }
            guard CACurrentMediaTime() - dragStartedAt >= ChatLayout.expandDelay else { return }
            expandPending = false
            model.historyDragging = true
            view.setNeedsLayout(); view.layoutIfNeeded(); sampleForMotion()
        }
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard !applying else { return }
            let away = scrollView.contentSize.height - scrollView.bounds.height - scrollView.contentOffset.y > ChatLayout.latestTolerance
            if !jumping {
                let reading = away || scrollView.isDragging || scrollView.isDecelerating
                if model.readingHistory != reading { model.readingHistory = reading }
            }
            decideExpand(scrollView)
            publishVisibleAuthors()
            publishHitRegions()
            if (scrollView.isDragging || scrollView.isDecelerating) && scrollView.contentOffset.y <= 0 { Task { await model.loadOlder() } }
            record()
        }
        func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
            // ゆっくり動かしたときは、指を離した所で止める。シュッとしたときは慣性に任せる。
            expandPending = false
            if abs(velocity.y) > ChatLayout.releaseFlick { flicking = true }
            if !flicking { targetContentOffset.pointee = scrollView.contentOffset }
        }
        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            if flicking && decelerate { return }
            let stopped = scrollView.contentOffset
            scrollView.setContentOffset(stopped, animated: false)
            finishScroll(scrollView)
        }
        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { finishScroll(scrollView) }
        private func finishScroll(_ scrollView: UIScrollView) {
            flicking = false; expandPending = false
            model.scrollEnded(awayFromLatest: scrollView.contentSize.height - scrollView.bounds.height - scrollView.contentOffset.y > ChatLayout.latestTolerance)
            view.setNeedsLayout(); view.layoutIfNeeded(); sampleForMotion(); record()
        }
        override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); appearedAt = CACurrentMediaTime() }
        func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { jumping = false; model.readingHistory = false; model.newMessages = false; record() }
        private func sampleForMotion() {
            #if DEBUG
            guard GestureTrace.shared.enabled else { return }
            samplingUntil = CACurrentMediaTime() + ChatLayout.revealDuration + 0.5
            if displayLink == nil {
                let link = CADisplayLink(target: self, selector: #selector(sampleFrame))
                link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30)
                link.add(to: .main, forMode: .common); displayLink = link
            }
            #endif
        }
        @objc private func sampleFrame() {
            record()
            if !surface.scroll.isDragging && !surface.scroll.isDecelerating && !jumping && CACurrentMediaTime() > samplingUntil { displayLink?.invalidate(); displayLink = nil }
        }
        private func record() {
            #if DEBUG
            guard GestureTrace.shared.enabled, let window = view.window else { return }
            let scroll = surface.scroll
            let point = scroll.panGestureRecognizer.location(in: window)
            let row = fingerRow ?? orderedIDs.last
            let rect = row.flatMap { sizes[$0] }.map { scroll.convert($0, to: window) } ?? .zero
            let top = (mask.presentation()?.locations ?? mask.locations)?[1].doubleValue ?? 0
            GestureTrace.shared.record(["time": CACurrentMediaTime(), "offset": scroll.contentOffset.y, "height": scroll.bounds.height * (1 - top), "viewport": scroll.bounds.height, "rowY": rect.minY, "rowBottom": rect.maxY, "fingerY": point.y, "phase": scroll.isTracking ? 1 : jumping ? 2 : scroll.isDecelerating ? 3 : 0, "flick": flicking ? 1 : 0, "history": model.readingHistory ? 1 : 0, "count": Double(rows.count), "keyboard": model.keyboard ? 1 : 0])
            #endif
        }
        override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); displayLink?.invalidate(); displayLink = nil }
    }
}

// UIViewControllerRepresentableのSwiftUI側のhit領域も、実際の投稿の矩形に限定する。
struct ChatHistoryHitShape: Shape {
    var regions: [CGRect]
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for region in regions { path.addRect(region) }
        return path
    }
}

// 行全体のframeではなく、実際に文字・アイコンを描いた範囲を共有する。
struct ChatRowRegionsKey: PreferenceKey {
    static let defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) { value += nextValue() }
}
struct ChatHitRegion: ViewModifier {
    let space: String
    func body(content: Content) -> some View {
        content.background {
            GeometryReader { geometry in
                // 文字や写真の周り 10pt も、指が触れたらチャットの操作にする（それ以外は地図）。
                Color.clear.preference(key: ChatRowRegionsKey.self, value: [geometry.frame(in: .named(space)).insetBy(dx: -ChatLayout.hitMargin, dy: -ChatLayout.hitMargin)])
            }.allowsHitTesting(false)
        }
    }
}
