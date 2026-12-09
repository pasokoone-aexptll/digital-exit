import SwiftUI
import UIKit

struct ChatPanel: View {
    @Bindable var model: ChatPresentation
    @State private var hitRegions: [CGRect] = []
    @State private var footerHeight: CGFloat = 58
    @State private var inputWidth: CGFloat = 280
    private var multiline: Bool {
        if model.body.contains("\n") { return true }
        let font = ChatInputField.font
        let height = (model.body as NSString).boundingRect(with: CGSize(width: max(1, inputWidth - 59), height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font], context: nil).height
        return height > font.lineHeight + 1
    }
    private var inputShape: RoundedRectangle { RoundedRectangle(cornerRadius: multiline ? 25 : 22, style: .continuous) }
    var body: some View {
        VStack(spacing: 14) {
            ChatHistory(model: model, footerHeight: footerHeight + 14, hitRegions: { hitRegions = $0 })
                .contentShape(.interaction, ChatHistoryHitShape(regions: hitRegions))
                .overlay(alignment: .bottom) {
                    if model.showsJump {
                        Button { model.jumpLatest() } label: { Image(systemName: "chevron.down").font(.system(size: 13)).frame(width: 46, height: 26).glassSurface(.regular.asButton(), in: .capsule) }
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
                    VStack(spacing: 0) {
                        HStack(alignment: .top, spacing: 4) {
                            ChatInputField(text: $model.body, focused: $model.keyboard, multiline: multiline)
                                .frame(height: ChatInputField.height(for: model.body, width: inputWidth, multiline: multiline))
                                .accessibilityLabel(Copy("txt.chat.input_placeholder").text).accessibilityIdentifier("map.chat.act.input")
                                .overlay(alignment: .topLeading) {
                                    if model.body.isEmpty {
                                        CopyText(Copy("txt.chat.input_placeholder")).font(ComponentStyle.rounded(ChatLayout.inputFont)).foregroundStyle(.white.opacity(0.32))
                                            .frame(height: ChatInputField.singleHeight).allowsHitTesting(false).accessibilityHidden(true)
                                    }
                                }
                            if model.body.isEmpty {
                                CopyText(Copy("txt.chat.title")).font(ComponentStyle.rounded(11.73)).foregroundStyle(.white.opacity(0.29))
                                    .fixedSize().frame(height: ChatInputField.singleHeight).accessibilityIdentifier("map.chat.title")
                            }
                            if !multiline { Color.clear.frame(width: 55, height: 1).allowsHitTesting(false) }
                        }
                        if multiline { Color.clear.frame(height: 36).allowsHitTesting(false) }
                    }
                    Button { Task { await model.send() } } label: {
                        Image("chat-send").resizable().scaledToFit().frame(width: 17, height: 18).frame(width: 55, height: 36).glassSurface(.regular.tint(Color(red: 0, green: 122/255, blue: 1)).asButton(), in: .capsule)
                    }.buttonStyle(.plain).disabled(model.sending || model.writing)
                        .accessibilityLabel(Copy("txt.chat.send").text).accessibilityIdentifier("map.chat.act.send")
                        // 送信中は見た目を出さない（toast も出さない）。状態の目印だけ。
                        .overlay { if model.sending { Color.clear.frame(width: 0, height: 0).accessibilityIdentifier("map.chat.st.sending") } }
                }
                .animation(.smooth(duration: ChatInputField.duration), value: multiline)
                .animation(.smooth(duration: ChatInputField.duration), value: ChatInputField.height(for: model.body, width: inputWidth, multiline: multiline))
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { inputWidth = $0 }
                .padding(.leading, 17).padding(.trailing, 4).padding(.vertical, 4)
                .glassSurface(.regular, in: inputShape)
                .background(ChatOutsideTap(active: model.keyboard) { model.keyboard = false })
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

// チャットの入力欄。SwiftUI の縦に伸びる TextField は、入力中に値を空にしても表示が残ることがあるため UITextView で持つ。
// 高さは SwiftUI 側でアニメーションする。文字の上の余白は、1行は中央、複数行は欄の左の余白の半分。
struct ChatInputField: UIViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    var multiline: Bool
    static let font = UIFont(descriptor: UIFont.systemFont(ofSize: ChatLayout.inputFont).fontDescriptor.withDesign(.rounded)!, size: ChatLayout.inputFont)
    static let singleHeight: CGFloat = 36
    static let maxLines: CGFloat = 4
    // 複数行の文字の上の余白は、欄の外周から12（欄の上下の余白 4 を引いた分）。
    static let multilineTop: CGFloat = 12 - 4
    static var singleInset: CGFloat { (singleHeight - font.lineHeight) / 2 }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    // 親の状態の目印（st.ready など）で上書きされないよう、入力欄の目印を固定する。
    final class InputView: UITextView {
        override var accessibilityIdentifier: String? { get { "map.chat.act.input" } set {} }
    }
    func makeUIView(context: Context) -> UITextView {
        let view = InputView()
        view.backgroundColor = .clear
        view.font = Self.font
        view.textColor = .white
        view.tintColor = .systemBlue
        view.textContainer.lineFragmentPadding = 0
        view.textContainerInset = UIEdgeInsets(top: Self.singleInset, left: 0, bottom: Self.singleInset, right: 0)
        view.isScrollEnabled = false
        view.showsVerticalScrollIndicator = false
        view.keyboardAppearance = .dark
        view.delegate = context.coordinator
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.accessibilityIdentifier = "map.chat.act.input"
        view.accessibilityLabel = Copy("txt.chat.input_placeholder").text
        view.text = text
        return view
    }
    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        if view.text != text {
            // 変換中の文字は、送信で空にするとき以外は上書きしない。
            if text.isEmpty { view.unmarkText(); view.text = "" }
            else if view.markedTextRange == nil { view.text = text }
        }
        let inset = multiline ? UIEdgeInsets(top: Self.multilineTop, left: 0, bottom: Self.multilineTop, right: 0)
                              : UIEdgeInsets(top: Self.singleInset, left: 0, bottom: Self.singleInset, right: 0)
        if view.textContainerInset != inset {
            if context.transaction.animation != nil || context.coordinator.animateNext {
                UIView.animate(withDuration: ChatInputField.duration, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState]) { view.textContainerInset = inset; view.layoutIfNeeded() }
            } else { view.textContainerInset = inset }
        }
        context.coordinator.animateNext = false
        if focused, !view.isFirstResponder, view.window != nil { DispatchQueue.main.async { view.becomeFirstResponder() } }
        else if !focused, view.isFirstResponder { DispatchQueue.main.async { view.resignFirstResponder() } }
        context.coordinator.measure(view)
    }
    // 高さは ChatPanel が文字から決めて frame で渡す（アニメーションのため）。
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 200, height: proposal.height ?? Self.singleHeight)
    }
    static func height(for text: String, width: CGFloat, multiline: Bool) -> CGFloat {
        guard multiline else { return singleHeight }
        // 改行の直後の空の行も、文字を入れた行と同じ高さで測る。
        let measuring = text.isEmpty || text.hasSuffix("\n") ? text + " " : text
        let lines = (measuring as NSString).boundingRect(with: CGSize(width: max(1, width), height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font], context: nil).height
        return min(ceil(lines), ceil(font.lineHeight * maxLines)) + multilineTop * 2
    }
    static let duration: TimeInterval = 0.25

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: ChatInputField
        var animateNext = false
        init(_ parent: ChatInputField) { self.parent = parent }
        func textViewDidChange(_ view: UITextView) {
            // 欄の大きさの変化（ガラスの形を含む）を、送信ボタンの移動と同じ動きでアニメーションする。
            if parent.text != view.text { withAnimation(.smooth(duration: ChatInputField.duration)) { parent.text = view.text } }
            animateNext = true
            measure(view)
        }
        func textViewDidBeginEditing(_ view: UITextView) { if !parent.focused { parent.focused = true } }
        func textViewDidEndEditing(_ view: UITextView) { if parent.focused { parent.focused = false } }
        // 4行を超えたら欄の中でスクロールする。
        func measure(_ view: UITextView) {
            let width = max(1, view.bounds.width)
            let inset = view.textContainerInset
            let content = view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height - inset.top - inset.bottom
            let scroll = parent.multiline && content > ChatInputField.font.lineHeight * ChatInputField.maxLines + 1
            if view.isScrollEnabled != scroll { view.isScrollEnabled = scroll }
        }
    }
}
