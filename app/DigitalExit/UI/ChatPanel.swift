import SwiftUI

struct ChatPanel: View {
    @Bindable var model: ChatPresentation
    @FocusState private var focused: Bool
    @State private var position: String?
    @State private var atTop = false
    var body: some View {
        VStack(spacing: 14) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4.874) {
                        if model.hasMore {
                            Color.clear.frame(height: 1).onAppear { if model.expanded { Task { await model.loadOlder() } } }
                        }
                        if model.load.stateKey == "st.loading" { ProgressView().frame(maxWidth: .infinity) }
                        if model.showsEmpty {
                            ChatEmptyRow().accessibilityIdentifier("map.chat.st.empty")
                        } else if model.messages.isEmpty, model.load.stateKey == "st.error" {
                            ChatStatus(copy: Copy("txt.common.failed"))
                        }
                        ForEach(model.messages) { row in
                            ChatRow(message: row, model: model).id(row.id)

                        }
                    }.scrollTargetLayout().padding(.leading, 16.619).padding(.trailing, 19.552).padding(.top, 13.648)
                }.scrollPosition(id: $position, anchor: .top)
                    .defaultScrollAnchor(.bottom, for: .initialOffset)
                    .onScrollTargetVisibilityChange(idType: String.self) { ids in
                        model.visibleAuthors = Set(model.messages.filter { ids.contains($0.id) }.compactMap { $0.author["id"].string })
                    }
                    .onScrollPhaseChange { _, next in
                        if next == .interacting {
                            model.scrollStarted()
                            if atTop { Task { await model.loadOlder() } }
                        }
                    }
                    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y <= 0 } action: { _, top in
                        atTop = top
                        if top, model.expanded { Task { await model.loadOlder() } }
                    }
                    .onChange(of: model.jumpRevision) { _, _ in if let id = model.messages.last?.id { proxy.scrollTo(id, anchor: .bottom) } }
                    .accessibilityIdentifier("map.chat.act.load_older")
                    .overlay(alignment: .bottom) {
                        if model.showsJump {
                            Button { model.jumpLatest() } label: { Image(systemName: "chevron.down").font(.system(size: 13)).frame(width: 46, height: 26).glassEffect(.regular, in: .capsule) }
                                .buttonStyle(.plain).accessibilityLabel(Copy("txt.chat.jump_latest").text).accessibilityIdentifier("map.chat.act.jump_latest")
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
                                PersonChip(photo: model.images[person["avatar_path"].string ?? ""].map { Image(uiImage: $0) } ?? Image(uiImage: UIImage()), name: person["name"].string ?? "", onSelect: {}, person: person)
                                Button { model.removeMention(person) } label: { Image(systemName: "xmark") }
                                    .accessibilityLabel(Copy("txt.common.delete").text)
                            }
                        } }
                    }.accessibilityIdentifier("map.chat.mention_selected")
                }
                if model.sending { ChatStatus(copy: Copy("txt.common.saving")).accessibilityIdentifier("map.chat.st.sending") }
                else if model.mentionLimit { ChatStatus(copy: Copy("txt.chat.mention_limit", String(ChatRules.mentionLimit))).accessibilityIdentifier("map.chat.st.mention_limit") }
                else if model.restricted || model.error?.key == "txt.common.restricted" {
                    ChatStatus(copy: model.restrictionCopy).accessibilityIdentifier("map.chat.st.restricted")
                } else if let error = model.error {
                    ChatStatus(copy: error).modifier(OptionalIdentifier(identifier: error.key == "txt.common.offline_write" ? "map.chat.st.send_failed" : nil))
                }
                HStack(spacing: 4) {
                    TextField(Copy("txt.chat.input_placeholder").text, text: $model.body, axis: .vertical)
                        .font(ComponentStyle.rounded(15.64)).focused($focused).lineLimit(1...4)
                        .accessibilityLabel(Copy("txt.chat.input_placeholder").text).accessibilityIdentifier("map.chat.act.input")
                    if model.body.isEmpty {
                        CopyText(Copy("txt.chat.title")).font(ComponentStyle.rounded(11.73)).foregroundStyle(.white.opacity(0.29))
                            .fixedSize().accessibilityIdentifier("map.chat.title")
                    }
                    Button { Task { await model.send() } } label: {
                        Image("chat-send").resizable().scaledToFit().frame(width: 17, height: 18).frame(width: 55, height: 36).glassEffect(.regular.tint(Color(red: 0, green: 122/255, blue: 1)), in: .capsule)
                    }.buttonStyle(.plain).disabled(model.sending || model.writing)
                        .accessibilityLabel(Copy("txt.chat.send").text).accessibilityIdentifier("map.chat.act.send")
                }.padding(.leading, 17).padding(.trailing, 4).padding(.vertical, 4).glassEffect(.regular, in: .capsule)
            }.padding(.horizontal, 14).padding(.bottom, 14)
        }
        .background {
            // Figma 65:4992: 上端から背景をぼかし、高さ57.995%で #161515 に到達。
            // yumegaoka と同じく背景だけを処理し、投稿の文字・写真はぼかさない。
            ChatBackdrop()
                .mask(alignment: .top) {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 24)
                        Color.black
                    }
                }.padding(.top, -24)
            LinearGradient(stops: [.init(color: .clear, location: 0),
                                   .init(color: Color(red: 22/255, green: 21/255, blue: 21/255), location: 0.57995)],
                           startPoint: .top, endPoint: .bottom)
        }
        .accessibilityIdentifier(model.load.stateKey)
        .task(id: model.body) { await model.search() }
        .onChange(of: focused) { _, value in model.keyboard = value }
        .onChange(of: model.keyboard) { _, value in focused = value }
        .onAppear { focused = model.keyboard }
    }
    private func chip(_ person: JSONValue, onSelect: @escaping () -> Void) -> some View {
        PersonChip(photo: model.images[person["avatar_path"].string ?? ""].map { Image(uiImage: $0) } ?? Image(uiImage: UIImage()),
                   name: person["name"].string ?? "", withdrawn: person["id"] == .null, onSelect: onSelect)
    }
}

// UIKit の公開 API で背景だけにぼかしを適用する。Material の全面適用で
// 地図を塗りつぶさないよう、効果の進行度を見比べ用の視覚値として固定する。
private struct ChatBackdrop: UIViewRepresentable {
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
                    Image("chat-arrival").resizable().scaledToFit().frame(width: 35, height: 35)
                } else {
                    Button { if !message.mine { safety?.openPerson(message.author) } } label: {
                        (model.images[message.author["avatar_path"].string ?? ""].map { Image(uiImage: $0) } ?? Image(uiImage: UIImage()))
                            .resizable().scaledToFill().frame(width: 35, height: 35).clipShape(.rect(cornerRadius: 8))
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
                    if message.arrival {
                        CopyText(Copy("txt.chat.arrival_format", message.author["name"].string ?? Copy("txt.common.withdrawn_person").text))
                            .font(ComponentStyle.rounded(14.66, .semibold)).foregroundStyle(.white.opacity(0.61))
                    } else {
                        Text(highlighted).font(ComponentStyle.rounded(14.66, .semibold)).accessibilityIdentifier("map.chat.messages.row.body")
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
