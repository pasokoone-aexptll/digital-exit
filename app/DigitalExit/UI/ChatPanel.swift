import SwiftUI

struct ChatPanel: View {
    @Bindable var model: ChatPresentation
    @FocusState private var focused: Bool
    var availableHeight: CGFloat = 600
    var collapsedHeight: CGFloat = 297.323
    @State private var footerHeight: CGFloat = 58
    @State private var inputWidth: CGFloat = 0
    @State private var textWidth: CGFloat = 0
    private var multiline: Bool { ChatLayout.multiline(body: model.body, textWidth: textWidth, width: inputWidth) }
    private var inputLayout: AnyLayout {
        multiline ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 8)) : AnyLayout(HStackLayout(spacing: 4))
    }
    var body: some View {
        VStack(spacing: 14) {
            GeometryReader { geometry in
                ChatHistory(model: model, viewport: max(0, availableHeight - footerHeight - 14),
                            revealed: geometry.size.height,
                            topPadding: max(0, availableHeight - collapsedHeight))
                    .accessibilityIdentifier("map.chat.act.load_older")
                    .frame(height: max(0, availableHeight - footerHeight - 14))
                    .frame(height: geometry.size.height, alignment: .bottom)
                    .mask(alignment: .top) {
                        VStack(spacing: 0) {
                            LinearGradient(colors: [.clear, .white], startPoint: .top, endPoint: .bottom).frame(height: ChatLayout.fade)
                            Color.white
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if model.showsJump {
                            Button { model.jumpLatest(); focused = false } label: {
                                Image(systemName: "chevron.down").font(.system(size: 13))
                                    .frame(width: 48, height: 30).glassEffect(.regular, in: .capsule)
                            }.buttonStyle(.plain).accessibilityLabel(Copy("txt.chat.jump_latest").text)
                                .accessibilityIdentifier("map.chat.act.jump_latest")
                        }
                    }
            }
            VStack(spacing: 6) {
                if !model.candidates.isEmpty {
                    ScrollView(.horizontal) {
                        HStack { ForEach(Array(model.candidates.enumerated()), id: \.offset) { _, person in
                            chip(person) { model.selectMention(person) }
                        } }.padding(8)
                    }.background(.ultraThinMaterial, in: .rect(cornerRadius: 14)).accessibilityIdentifier("map.chat.mention_candidates")
                }
                if !model.selected.isEmpty {
                    ScrollView(.horizontal) {
                        HStack { ForEach(Array(model.selected.enumerated()), id: \.offset) { _, person in
                            HStack {
                                PersonChip(photo: person.storageImage().flatMap { model.images[$0] }.map { Image(uiImage: $0) } ?? Image(uiImage: UIImage()), name: person["name"].string ?? "", onSelect: {}, person: person)
                                Button { model.removeMention(person) } label: { Image(systemName: "xmark") }
                                    .accessibilityLabel(Copy("txt.common.delete").text)
                            }
                        } }
                    }.accessibilityIdentifier("map.chat.mention_selected")
                }
                if model.mentionLimit { ChatStatus(copy: Copy("txt.chat.mention_limit", String(ChatRules.mentionLimit))).accessibilityIdentifier("map.chat.st.mention_limit") }
                else if model.restricted || model.error?.key == "txt.common.restricted" {
                    ChatStatus(copy: model.restrictionCopy).accessibilityIdentifier("map.chat.st.restricted")
                } else if let error = model.error {
                    ChatStatus(copy: error).modifier(OptionalIdentifier(identifier: error.key == "txt.common.offline_write" ? "map.chat.st.send_failed" : nil))
                }
                inputLayout {
                    TextField(Copy("txt.chat.input_placeholder").text, text: $model.body, prompt: Text(Copy("txt.chat.input_placeholder").text).foregroundStyle(.white.opacity(0.32)), axis: .vertical)
                        .font(ComponentStyle.rounded(ChatLayout.inputFontSize)).focused($focused).lineLimit(1...4)
                        .accessibilityLabel(Copy("txt.chat.input_placeholder").text).accessibilityIdentifier("map.chat.act.input")
                        .background(ChatOutsideTap(active: focused) { focused = false })
                    if model.body.isEmpty {
                        CopyText(Copy("txt.chat.title")).font(ComponentStyle.rounded(11.73)).foregroundStyle(.white.opacity(0.29))
                            .fixedSize().accessibilityIdentifier("map.chat.title")
                    }
                    Button { Task { await model.send() } } label: {
                        Group {
                            if model.sending { ProgressView().accessibilityIdentifier("map.chat.st.sending") }
                            else { Image("chat-send").resizable().scaledToFit().frame(width: 17, height: 18) }
                        }.frame(width: 55, height: 36).glassEffect(.regular.tint(Color(red: 0, green: 122/255, blue: 1)), in: .capsule)
                    }.buttonStyle(.plain).disabled(model.sending || model.writing)
                        .accessibilityLabel(Copy("txt.chat.send").text).accessibilityIdentifier("map.chat.act.send")
                }.frame(maxWidth: .infinity)
                    .padding(.leading, multiline ? ChatLayout.inputInset : 17)
                    .padding(.trailing, multiline ? ChatLayout.inputInset : 4)
                    .padding(.vertical, multiline ? ChatLayout.inputInset : 4)
                    .glassEffect(.regular, in: multiline ? AnyShape(.rect(cornerRadius: ChatLayout.inputCornerRadius)) : AnyShape(Capsule()))
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { inputWidth = $0 }
                    .overlay {
                        Text(verbatim: model.body).font(ComponentStyle.rounded(ChatLayout.inputFontSize))
                            .fixedSize().hidden().accessibilityHidden(true).allowsHitTesting(false)
                            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 }
                    }
            }.padding(.horizontal, 14).padding(.bottom, 14)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footerHeight = $0 }
        }
        .accessibilityIdentifier(model.load.stateKey)
        .task(id: model.body) { await model.search() }
        .onChange(of: focused) { _, value in model.keyboard = value }
        .onChange(of: model.keyboard) { _, value in focused = value }
        .onAppear { focused = model.keyboard }
    }
    private func chip(_ person: JSONValue, onSelect: @escaping () -> Void) -> some View {
        PersonChip(photo: person.storageImage().flatMap { model.images[$0] }.map { Image(uiImage: $0) } ?? Image(uiImage: UIImage()),
                   name: person["name"].string ?? "", withdrawn: person["id"] == .null, onSelect: onSelect)
    }
}

struct ChatEmptyRow: View {
    var body: some View {
        CopyText(Copy("txt.chat.empty"))
            .font(ComponentStyle.rounded(14.66, .semibold)).foregroundStyle(.white.opacity(0.61))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ChatStatus: View {
    let copy: Copy
    var body: some View {
        Toast(copy: copy)
    }
}

struct ChatRow: View {
    @Environment(\.safety) private var safety
    let message: ChatMessage
    @Bindable var model: ChatPresentation
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ZStack(alignment: .topLeading) {
                if message.arrival {
                    Image("chat-arrival").resizable().scaledToFit().frame(width: 35, height: 35).background(ChatHitArea(id: message.id))
                } else {
                    Button { if !message.mine { safety?.openPerson(message.author) } } label: {
                        (message.author.storageImage().flatMap { model.images[$0] }.map { Image(uiImage: $0) } ?? Image(uiImage: UIImage()))
                            .resizable().scaledToFill().frame(width: 35, height: 35).background(ChatHitArea(id: message.id)).clipShape(.rect(cornerRadius: 8))
                    }.buttonStyle(.plain).accessibilityLabel(message.author["name"].string ?? Copy("txt.common.withdrawn_person").text)
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        if !message.arrival {
                            PersonChip(photo: Image(uiImage: UIImage()), name: message.author["name"].string ?? "", withdrawn: message.author["id"] == .null,
                                       isSelf: message.mine, nameOnly: true, onSelect: {}, person: message.author)
                                .accessibilityIdentifier("map.chat.messages.row.author")
                        }
                        Text(verbatim: ChatDate.text(message.created, key: "txt.format.time", now: model.now))
                            .font(ComponentStyle.rounded(13.62, .semibold)).foregroundStyle(ComponentStyle.meta)
                            .accessibilityIdentifier("map.chat.messages.row.time")
                        if !message.arrival, let level = message.level(now: model.now) {
                            CopyText(Copy("txt.chat.level_format", String(level))).font(ComponentStyle.rounded(14.52, .bold))
                                .foregroundStyle(.white).background(ComponentStyle.badge).accessibilityIdentifier("map.chat.messages.row.level")
                        }
                    }
                    .background(ChatHitArea(id: message.id))
                    if message.arrival {
                        CopyText(Copy("txt.chat.arrival_format", message.author["name"].string ?? Copy("txt.common.withdrawn_person").text))
                            .font(ComponentStyle.rounded(16, .semibold)).foregroundStyle(.white.opacity(0.61))
                            .background(ChatHitArea(id: message.id))
                    } else {
                        Text(highlighted).font(ComponentStyle.rounded(16, .semibold)).background(ChatHitArea(id: message.id)).accessibilityIdentifier("map.chat.messages.row.body")
                    }
                }.padding(.leading, 43)
            }
        }.frame(maxWidth: .infinity, minHeight: 38.603, alignment: .topLeading)
            .opacity(message.mine ? 0.9 : 1)
            .modifier(OptionalIdentifier(identifier: message.arrival ? "map.chat.messages.row.st.arrival" : nil))
            .modifier(OptionalIdentifier(identifier: !message.arrival && !message.mine ? "map.chat.messages.row.st.post" : nil))
            .modifier(OptionalIdentifier(identifier: !message.arrival && message.mine ? "map.chat.messages.row.st.mine" : nil))
            .contextMenu {
                if message.mine && !message.arrival {
                    Button(role: .destructive) { Task { await model.delete(message) } } label: { CopyText(Copy("txt.common.delete")) }
                } else if !message.mine {
                    if !message.arrival { Button { safety?.openReport(.message(message)) } label: { CopyText(Copy("txt.report.report")) } }
                    Button(role: .destructive) { model.requestBlock(message) } label: { CopyText(Copy("txt.block.block")) }
                }
            }.accessibilityIdentifier("map.chat.messages.row.act.long_press")
    }
    private var highlighted: AttributedString {
        var text = AttributedString(message.value["body"].string ?? "")
        text.foregroundColor = .white.opacity(0.61)
        for mention in message.value["mentions"].list {
            guard let name = mention["name_at_send"].string else { continue }
            var start = text.startIndex
            while start < text.endIndex, let range = text[start...].range(of: "@" + name) {
                text[range].foregroundColor = .blue; start = range.upperBound
            }
        }
        return text
    }
}

// yumegaoka: viewport は固定し、下端を固定したまま上側だけを見せる。
enum ChatLayout {
    static let fade: CGFloat = 40
    static let motion = Animation.easeInOut(duration: 0.24)
    static let inputFontSize: CGFloat = 15.64
    static let inputInset: CGFloat = 13
    static let inputCornerRadius: CGFloat = 24
    static func multiline(body: String, textWidth: CGFloat, width: CGFloat) -> Bool {
        // 1行時の左右余白・送信ボタン・間隔を差し引く。配置変更で判定幅を変えない。
        body.contains("\n") || (width > 0 && textWidth > width - 17 - 4 - 55 - 4)
    }
    static func contentHeight(rows: CGFloat, viewport: CGFloat, padding: CGFloat) -> CGFloat {
        max(viewport, rows + padding)
    }
    static func accepts(_ point: CGPoint, bounds: CGRect, revealed: CGFloat, regions: [CGRect]) -> Bool {
        point.y >= bounds.maxY - revealed && bounds.contains(point) && regions.contains { $0.contains(point) }
    }
}

struct ChatBackground: View {
    let expanded: Bool
    let shadeHeight: CGFloat
    var body: some View {
        ZStack(alignment: .bottom) {
            GeometryReader { geometry in
                MapBackdrop().mask(alignment: .bottom) {
                    Rectangle().frame(height: expanded ? geometry.size.height : 0)
                }
            }.animation(ChatLayout.motion, value: expanded)
            ChatBottomBlur().frame(height: shadeHeight).mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white.opacity(0.2), location: 0.3),
                                       .init(color: .white, location: 1)], startPoint: .top, endPoint: .bottom)
            }
            LinearGradient(stops: [.init(color: .clear, location: 0),
                                   .init(color: Color(red: 22/255, green: 21/255, blue: 21/255), location: 0.57995)],
                           startPoint: .top, endPoint: .bottom).frame(height: shadeHeight)
        }
    }
}

private struct ChatBottomBlur: UIViewRepresentable {
    func makeUIView(context: Context) -> UIVisualEffectView {
        let view = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: UIVisualEffectView, context: Context) {}
}

// 本文・名前・写真の矩形だけを native hitTest に渡す。余白の pan/pinch は地図へ通す。
struct ChatHitArea: UIViewRepresentable {
    var id: String
    final class Marker: UIView { var rowID = "" }
    func makeUIView(context: Context) -> Marker { let view = Marker(); view.isUserInteractionEnabled = false; return view }
    func updateUIView(_ view: Marker, context: Context) { view.rowID = id }
}

final class ChatScrollSurface: UIScrollView {
    var revealed: CGFloat = 0
    var markers: [ChatHitArea.Marker] {
        func collect(_ view: UIView) -> [ChatHitArea.Marker] {
            if let marker = view as? ChatHitArea.Marker { return [marker] }
            return view.subviews.flatMap(collect)
        }
        return subviews.flatMap(collect)
    }
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard ChatLayout.accepts(point, bounds: bounds, revealed: revealed,
                                 regions: markers.map { $0.convert($0.bounds, to: self) }) else { return nil }
        return super.hitTest(point, with: event)
    }
}

struct ChatHistory: UIViewControllerRepresentable {
    @Environment(\.safety) private var safety
    let model: ChatPresentation
    let viewport: CGFloat
    let revealed: CGFloat
    let topPadding: CGFloat
    func makeUIViewController(context: Context) -> Controller { Controller(model: model) }
    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.scroll.revealed = revealed
        controller.viewport = viewport
        controller.topPadding = topPadding
        let newest = controller.latest
        let added = Set(model.messages.filter { row in newest.map { ChatPresentation.ordered($0, row) } == true }.map(\.id))
        controller.latest = model.messages.last
        controller.host.rootView = AnyView(VStack(alignment: .leading, spacing: 4.874) {
            if model.load.stateKey == "st.loading" { ProgressView().frame(maxWidth: .infinity) }
            if model.showsEmpty { ChatEmptyRow().accessibilityIdentifier("map.chat.st.empty") }
            else if model.messages.isEmpty, model.load.stateKey == "st.error" { ChatStatus(copy: Copy("txt.common.failed")) }
            ForEach(model.messages) { row in
                ChatMessageReveal(animate: added.contains(row.id) && !model.expanded) { ChatRow(message: row, model: model) }
            }
        }.padding(.horizontal, 17).padding(.bottom, 4).environment(\.safety, safety))
        controller.jump = model.jumpRevision
        controller.view.setNeedsLayout()
    }
    final class Controller: UIViewController, UIScrollViewDelegate {
        let model: ChatPresentation
        let scroll = ChatScrollSurface()
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        var latest: ChatMessage?
        var viewport: CGFloat = 0
        var topPadding: CGFloat = 0
        var jump = UUID()
        private var appliedJump: UUID?
        private var anchor: (String, CGFloat)?
        private(set) var animatingJump = false
        init(model: ChatPresentation) { self.model = model; super.init(nibName: nil, bundle: nil) }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        override func loadView() {
            view = scroll; scroll.delegate = self; scroll.backgroundColor = .clear
            scroll.contentInsetAdjustmentBehavior = .never
            scroll.showsVerticalScrollIndicator = false
            scroll.alwaysBounceVertical = true
            scroll.bounces = false
            scroll.keyboardDismissMode = .interactive
            scroll.accessibilityIdentifier = "map.chat.act.load_older"
            host.safeAreaRegions = []
            addChild(host); scroll.addSubview(host.view); host.didMove(toParent: self)
            host.view.backgroundColor = .clear
        }
        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            guard scroll.bounds.width > 0 else { return }
            let size = host.sizeThatFits(in: CGSize(width: scroll.bounds.width, height: .greatestFiniteMagnitude))
            let height = ChatLayout.contentHeight(rows: size.height, viewport: viewport, padding: topPadding)
            host.view.frame = CGRect(x: 0, y: height - size.height, width: scroll.bounds.width, height: size.height)
            host.view.layoutIfNeeded()
            scroll.contentSize = CGSize(width: scroll.bounds.width, height: height)
            if appliedJump != jump {
                animatingJump = appliedJump != nil && model.animatedJumpRevision == jump
                appliedJump = jump
                scroll.setContentOffset(CGPoint(x: 0, y: max(0, height - viewport)), animated: animatingJump)
            } else if !animatingJump, let anchor, let marker = scroll.markers.first(where: { $0.rowID == anchor.0 }) {
                scroll.contentOffset.y = marker.convert(marker.bounds, to: scroll).minY - anchor.1
            }
            rememberAnchor()
        }
        private func rememberAnchor() {
            let visible = scroll.markers.filter {
                $0.convert($0.bounds, to: scroll).intersects(CGRect(x: 0, y: scroll.bounds.maxY - scroll.revealed,
                                                                                width: scroll.bounds.width, height: scroll.revealed))
            }
            if let first = visible.first {
                anchor = (first.rowID, first.convert(first.bounds, to: scroll).minY - scroll.contentOffset.y)
            }
            let ids = Set(visible.map(\.rowID))
            let authors = Set(model.messages.filter { ids.contains($0.id) }.compactMap { $0.author["id"].string })
            // UIKit layout 中に Observation を更新しない。
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.model.visibleAuthors != authors { self.model.visibleAuthors = authors }
                let atLatest = self.scroll.contentOffset.y >= max(0, self.scroll.contentSize.height - self.viewport) - 1
                if self.model.atLatest != atLatest { self.model.atLatest = atLatest }
            }
        }
        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            animatingJump = false
            rememberAnchor(); model.keyboard = false
            withAnimation(ChatLayout.motion) { model.scrollStarted() }
        }
        func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                       targetContentOffset: UnsafeMutablePointer<CGPoint>) {
            targetContentOffset.pointee = scrollView.contentOffset
        }
        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            scrollView.setContentOffset(scrollView.contentOffset, animated: false)
            rememberAnchor()
            withAnimation(ChatLayout.motion) { model.scrollEnded() }
        }
        func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
            animatingJump = false; rememberAnchor()
        }
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            if scroll.isDragging || scroll.isDecelerating || animatingJump { rememberAnchor() }
            if model.expanded, scroll.contentOffset.y <= 0 { Task { await model.loadOlder() } }
        }
    }
}

// yumegaoka の window tap と同様。標準の入力と IME は SwiftUI/UIKit に任せる。
struct ChatOutsideTap: UIViewRepresentable {
    let active: Bool
    let dismiss: () -> Void
    final class Surface: UIView, UIGestureRecognizerDelegate {
        var dismiss: () -> Void = {}
        var active = false { didSet { install() } }
        private var tap: UITapGestureRecognizer?
        override func didMoveToWindow() { super.didMoveToWindow(); install() }
        func install() {
            if let tap { tap.view?.removeGestureRecognizer(tap) }; tap = nil
            guard active, let window else { return }
            let gesture = UITapGestureRecognizer(target: self, action: #selector(tapped))
            gesture.cancelsTouchesInView = false; gesture.delaysTouchesEnded = false; gesture.delegate = self
            window.addGestureRecognizer(gesture); tap = gesture
        }
        @objc private func tapped() { dismiss() }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            !bounds.contains(touch.location(in: self))
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
    func makeUIView(context: Context) -> Surface { let view = Surface(); view.isUserInteractionEnabled = false; return view }
    func updateUIView(_ view: Surface, context: Context) { view.dismiss = dismiss; view.active = active }
    static func dismantleUIView(_ view: Surface, coordinator: ()) { view.active = false }
}


struct ChatMessageReveal<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible: Bool
    let content: Content
    init(animate: Bool, @ViewBuilder content: () -> Content) {
        _visible = State(initialValue: !animate); self.content = content()
    }
    var body: some View {
        content.opacity(visible ? 1 : 0).offset(y: visible || reduceMotion ? 0 : 8)
            .onAppear {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.26)) { visible = true }
            }
    }
}
