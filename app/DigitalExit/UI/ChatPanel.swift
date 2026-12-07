import SwiftUI

struct ChatPanel: View {
    @Bindable var model: ChatPresentation
    @FocusState private var focused: Bool
    @State private var hitRegions: [CGRect] = []
    @State private var footerHeight: CGFloat = 58
    @State private var inputWidth: CGFloat = 280
    private var multiline: Bool {
        if model.body.contains("\n") { return true }
        let font = UIFont(descriptor: UIFont.systemFont(ofSize: ChatLayout.inputFont).fontDescriptor.withDesign(.rounded)!, size: ChatLayout.inputFont)
        let height = (model.body as NSString).boundingRect(with: CGSize(width: max(1, inputWidth - 59), height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font], context: nil).height
        return height > font.lineHeight + 1
    }
    private var inputShape: AnyShape { multiline ? AnyShape(RoundedRectangle(cornerRadius: 25)) : AnyShape(Capsule()) }
    var body: some View {
        VStack(spacing: 14) {
            ChatHistory(model: model, footerHeight: footerHeight + 14, hitRegions: { hitRegions = $0 })
                .contentShape(.interaction, ChatHistoryHitShape(regions: hitRegions))
                .overlay(alignment: .bottom) {
                    if model.showsJump {
                        Button { model.jumpLatest() } label: { Image(systemName: "chevron.down").font(.system(size: 13)).frame(width: 46, height: 26).glassEffect(.regular, in: .capsule) }
                            .buttonStyle(.plain).accessibilityLabel(Copy("txt.chat.jump_latest").text).accessibilityIdentifier("map.chat.act.jump_latest")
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
                if !model.sending && model.mentionLimit { ChatStatus(copy: Copy("txt.chat.mention_limit", String(ChatRules.mentionLimit))).accessibilityIdentifier("map.chat.st.mention_limit") }
                else if !model.sending && (model.restricted || model.error?.key == "txt.common.restricted") {
                    ChatStatus(copy: model.restrictionCopy).accessibilityIdentifier("map.chat.st.restricted")
                } else if !model.sending, let error = model.error {
                    ChatStatus(copy: error).modifier(OptionalIdentifier(identifier: error.key == "txt.common.offline_write" ? "map.chat.st.send_failed" : nil))
                }
                ZStack(alignment: .bottomTrailing) {
                    VStack(spacing: 4) {
                        HStack(spacing: 4) {
                            TextField(Copy("txt.chat.input_placeholder").text, text: $model.body, prompt: Text(Copy("txt.chat.input_placeholder").text).foregroundStyle(.white.opacity(0.32)), axis: .vertical)
                                .font(ComponentStyle.rounded(ChatLayout.inputFont)).focused($focused).lineLimit(1...4)
                                .accessibilityLabel(Copy("txt.chat.input_placeholder").text).accessibilityIdentifier("map.chat.act.input")
                            if model.body.isEmpty {
                                CopyText(Copy("txt.chat.title")).font(ComponentStyle.rounded(11.73)).foregroundStyle(.white.opacity(0.29))
                                    .fixedSize().accessibilityIdentifier("map.chat.title")
                            }
                            if !multiline { Color.clear.frame(width: 55, height: 1).allowsHitTesting(false) }
                        }.frame(minHeight: 36)
                        if multiline { Color.clear.frame(height: 36).allowsHitTesting(false) }
                    }
                    Button { Task { await model.send() } } label: {
                        Image("chat-send").resizable().scaledToFit().frame(width: 17, height: 18).frame(width: 55, height: 36).glassEffect(.regular.tint(Color(red: 0, green: 122/255, blue: 1)), in: .capsule)
                    }.buttonStyle(.plain).disabled(model.sending || model.writing)
                        .accessibilityLabel(Copy("txt.chat.send").text).accessibilityIdentifier("map.chat.act.send")
                        // 送信中は見た目を出さない（toast も出さない）。状態の目印だけ。
                        .overlay { if model.sending { Color.clear.frame(width: 0, height: 0).accessibilityIdentifier("map.chat.st.sending") } }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { inputWidth = $0 }
                .padding(.leading, 17).padding(.trailing, 4).padding(.vertical, 4)
                .glassEffect(.regular, in: inputShape)
                .background(ChatOutsideTap(active: focused) { focused = false; model.keyboard = false })
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { rect in
                    #if DEBUG
                    GestureTrace.shared.record(["composerHeight": rect.height, "composerY": rect.minY, "multiline": multiline ? 1 : 0, "keyboard": model.keyboard ? 1 : 0])
                    #endif
                }
            }.padding(.horizontal, 14).padding(.bottom, 14)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footerHeight = $0 }
        }
        .background { ChatBackdrop(expanded: model.historyDragging) }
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
    private var hitSpace: String { "chat-row-" + message.id }
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ZStack(alignment: .topLeading) {
                if message.arrival {
                    Image("chat-arrival").resizable().scaledToFit().frame(width: 35, height: 35)
                        .modifier(ChatHitRegion(space: hitSpace))
                } else {
                    Button { if !message.mine { safety?.openPerson(message.author) } } label: {
                        (message.author.storageImage().flatMap { model.images[$0] }.map { Image(uiImage: $0) } ?? Image(uiImage: UIImage()))
                            .resizable().scaledToFill().frame(width: 35, height: 35).clipShape(.rect(cornerRadius: 8))
                            .modifier(ChatHitRegion(space: hitSpace))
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
                    }.modifier(ChatHitRegion(space: hitSpace))
                    if message.arrival {
                        CopyText(Copy("txt.chat.arrival_format", message.author["name"].string ?? Copy("txt.common.withdrawn_person").text))
                            .font(ComponentStyle.rounded(14.66, .semibold)).foregroundStyle(.white.opacity(0.61))
                            .modifier(ChatHitRegion(space: hitSpace))
                    } else {
                        Text(highlighted).font(ComponentStyle.rounded(14.66, .semibold)).accessibilityIdentifier("map.chat.messages.row.body")
                            .modifier(ChatHitRegion(space: hitSpace))
                    }
                }.padding(.leading, 43)
            }
        }.frame(maxWidth: .infinity, minHeight: 38.603, alignment: .topLeading)
            .coordinateSpace(name: hitSpace)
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
