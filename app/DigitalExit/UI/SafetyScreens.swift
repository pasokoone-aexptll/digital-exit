import SwiftUI

struct SafetyBack: View {
    var cancel = false
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: "chevron.left").font(.system(size: 22)).frame(width: 48, height: 48) }
            .buttonStyle(.plain).glassSurface(.regular.asButton(), in: .circle).foregroundStyle(.black)
            .accessibilityLabel(Copy(cancel ? "txt.common.cancel" : "txt.common.back").text)
    }
}
struct SafetyButton: View {
    let copy: Copy
    var tint: Color = .blue
    var width: CGFloat = 196
    var height: CGFloat = 49
    let action: () -> Void
    var body: some View {
        Group {
            if height < 49 {
                Button(action: action) { CopyText(copy).font(ComponentStyle.rounded(17, .semibold)).foregroundStyle(.white).frame(width: width, height: height) }
                    .buttonStyle(.plain).glassSurface(.regular.tint(tint).asButton(), in: .capsule)
            } else {
                Button(action: action) { CopyText(copy).font(ComponentStyle.rounded(17, .semibold)).foregroundStyle(.white).frame(maxWidth: .infinity) }
                    .glassButton(prominent: true).tint(tint).controlSize(.large).frame(width: width, height: height)
            }
        }.accessibilityLabel(copy.text)
    }
}
struct SafetyPhoto: View {
    var image: UIImage?
    var side: CGFloat = 125
    var body: some View {
        Group { if let image { Image(uiImage: image).resizable().scaledToFill() } else { Color(white: 0.88) } }
            .frame(width: side, height: side).clipShape(.rect(cornerRadius: side * 0.22))
            .background { RoundedRectangle(cornerRadius: side * 0.22).stroke(Color(white: 242/255), lineWidth: 5).padding(-2.5) }
    }
}
struct BlockConfirmation: View {
    @Bindable var model: SafetyPresentation
    var body: some View {
        if let request = model.confirmation {
            ZStack {
                ConfirmDialog(title: Copy(request.blocked ? "txt.block.confirm" : "txt.block.unblock_confirm"),
                    detail: nil,
                    yes: Copy(request.blocked ? "txt.block.block" : "txt.block.unblock"), destructive: true, stacked: true,
                    onConfirm: { Task { await model.confirmBlock() } }, onCancel: model.cancelBlock).offset(y: -14)
            }
        }
    }
}
// blocks / person 専用。見本の中央揃えを、戻るボタンの幅から独立させる。
private struct BlockHeader: View {
    let back: () -> Void
    var body: some View {
        ZStack {
            SettingsTitle(copy: Copy("txt.settings.blocks")).padding(.top, -ComponentStyle.screenTop)
            HStack { SafetyBack(action: back); Spacer() }.padding(.horizontal, 23)
        }.frame(height: 48)
    }
}

enum BlockLayout {
    static let rowHeight: CGFloat = 74
    static let photoSide: CGFloat = 48
    static let photoRadius: CGFloat = 12
    static let rowRadius: CGFloat = 24
    static let unblockWidth: CGFloat = 60
    static let unblockHeight: CGFloat = 38
}

struct BlocksScreen: View {
    @Bindable var model: SafetyPresentation
    let back: () -> Void
    var bottomBar: AnyView
    // 入力欄の下にあるもの（注記と下のバー）の高さ。位置ではなく大きさなので、上げても変わらない。
    @State private var noteHeight: CGFloat = 0
    @State private var barHeight: CGFloat = 0
    @FocusState private var searchFocused: Bool
    // キーボードの上に入力欄を出すために上げる量。動かない値（画面の下端までの距離・下にあるものの高さ・キーボードの高さ）だけで決める。
    // 動かした入力欄の位置は測らない（測ると、下げる途中の位置を元の位置と取り違えて、次に上げる量が 0 になる）。
    private func fieldLift(_ geo: GeometryProxy) -> CGFloat {
        let keyboard = KeyboardInset.shared.height
        guard keyboard > 0 else { return 0 }
        let belowRoot = max(0, UIScreen.main.bounds.height - geo.frame(in: .global).maxY)
        return max(0, keyboard + 10 - belowRoot - noteHeight - barHeight)
    }
    var body: some View {
        GeometryReader { safe in
            GeometryReader { geo in
                ZStack(alignment: .top) {
                    Color(white: 246/255)
                    VStack(spacing: 0) {
                        BlockHeader {
                            if model.blockSearchPerson != nil { model.closeBlockResult() } else { back() }
                        }.accessibilityIdentifier("blocks.act.back")
                        // 候補から人を選ぶと、ブロックする画面が右から滑って入る。戻る・ブロックすると右へ滑って出る（オーナーの指示 2026-12-09）。
                        ZStack {
                            if let person = model.blockSearchPerson {
                                VStack(spacing: 0) {
                                    BlockPersonDetails(model: model, person: person, blocked: false, searchResult: true)
                                        .padding(.top, ComponentStyle.homeButton ? 90 : 139)
                                    Spacer(minLength: 0)
                                }.frame(maxWidth: .infinity).background(Color(white: 246/255))
                                    .transition(.move(edge: .trailing))
                            } else {
                                VStack(spacing: 0) {
                                    ScrollView {
                                        if model.blocks.value?["people"].list.isEmpty == true {
                                            VStack(spacing: 0) {
                                                ExitArtwork(width: 264, height: 317).padding(.top, 106)
                                                CopyText(Copy("txt.block.list_empty")).font(ComponentStyle.rounded(14, .semibold))
                                                    .foregroundStyle(Color(white: 0.75)).frame(maxWidth: .infinity)
                                                    .accessibilityIdentifier("blocks.list.st.empty")
                                            }
                                        } else if model.blocks.value != nil {
                                            LazyVStack { ForEach(Array((model.blocks.value?["people"].list ?? []).enumerated()), id: \.offset) { _, person in
                                                blockedRow(person).accessibilityIdentifier("blocks.list.row")
                                            } }.padding(.horizontal, 30).padding(.top, 46)
                                        }
                                        if model.blocks.stateKey == "st.loading" { ProgressView() }
                                        if model.blocks.stateKey == "st.offline" { CopyText(Copy("txt.common.offline_read")).foregroundStyle(.gray) }
                                        if model.blocks.stateKey == "st.error" {
                                            VStack(spacing: 0) {
                                                CopyText(Copy("txt.common.failed")).font(ComponentStyle.rounded(14, .semibold))
                                                    .foregroundStyle(Color(white: 158/255)).multilineTextAlignment(.center)
                                                    .frame(maxWidth: .infinity).frame(minHeight: 38, alignment: .top)
                                                SafetyButton(copy: Copy("txt.common.retry")) { Task { await model.refreshBlocks(); await model.search() } }
                                                    .padding(.top, 32)
                                            }.padding(.horizontal, 30).padding(.top, 175)
                                        }
                                    }
                                    // 候補の一覧と入力欄は、キーボードが出たらその上まで一緒に上げる（オーナーの指示 2026-12-08）。
                                    VStack(spacing: 0) {
                                        if model.results.value?["people"].list.isEmpty == true && !model.query.isEmpty {
                                            CopyText(Copy("txt.block.not_found")).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.gray)
                                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 25)
                                                .frame(height: 86).accessibilityIdentifier("blocks.results.st.empty")
                                        }
                                        let people = model.blockSuggestions
                                        if !people.isEmpty {
                                            ScrollView {
                                                LazyVStack(spacing: 6) {
                                                    ForEach(Array(people.enumerated()), id: \.offset) { _, person in suggestion(person) }
                                                }
                                            }.frame(height: min(CGFloat(people.count) * 80, ComponentStyle.homeButton ? 160 : 240))
                                                .scrollBounceBehavior(.basedOnSize).padding(.horizontal, 25).padding(.bottom, 10)
                                        }
                                        HStack(spacing: 10) {
                                            Text(verbatim: "@").font(ComponentStyle.rounded(22, .semibold)).foregroundStyle(Color(white: 168/255))
                                            TextField("", text: $model.query, prompt: Text(Copy("txt.block.search_placeholder").text).foregroundStyle(Color(white: 200/255)))
                                                .font(ComponentStyle.rounded(17, .semibold))
                                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                                .focused($searchFocused)
                                                .accessibilityLabel(Copy("txt.block.search_placeholder").text).accessibilityIdentifier("blocks.act.search")
                                            // 入力を消す（標準の消去ボタンと同じ）。
                                            if !model.query.isEmpty {
                                                Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 20)).foregroundStyle(Color(white: 196/255)) }
                                                    .buttonStyle(.plain).accessibilityLabel(Copy("txt.common.cancel").text)
                                            }
                                        }.padding(.horizontal, 14).frame(height: 53)
                                            .background(.white, in: .capsule).padding(.horizontal, 25)
                                        }.offset(y: -fieldLift(geo))
                                        CopyText(Copy("txt.block.note")).font(ComponentStyle.rounded(12, .semibold))
                                            .foregroundStyle(Color(white: 158/255)).multilineTextAlignment(.center)
                                            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 30).padding(.vertical, 16)
                                            .accessibilityIdentifier("blocks.note")
                                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { noteHeight = $0 }
                                }.background(Color(white: 246/255)).transition(.move(edge: .leading))
                            }
                        }.frame(maxHeight: .infinity).clipped()
                            .animation(.smooth(duration: 0.4), value: model.blockSearchPerson?["id"].string)
                        bottomBar.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
                    // 戻るボタンは、ほかの設定のページと同じく画面の上から 62（設定の中へ push しても上に隠れない）。
                    }.padding(.top, ComponentStyle.screenTop).accessibilityIdentifier(model.blocksLoad.stateKey)
                    // 知らせは戻るボタンと見出しのすぐ下の真ん中に出す。
                    Group {
                        if let message = model.message { Toast(copy: message, light: true) }
                        else if model.results.stateKey == "st.offline" { Toast(copy: Copy("txt.common.offline_read"), light: true) }
                    }.padding(.top, ComponentStyle.screenTop + 56).padding(.horizontal, 16)
                    BlockConfirmation(model: model)
                }.frame(width: geo.size.width, height: geo.size.height)
            }.ignoresSafeArea()
        }.preferredColorScheme(.light).accessibilityIdentifier("blocks")
            .task { await model.refreshBlocks(); await model.search() }
            .task(id: model.query) { await model.search() }
    }
    // 候補の行：押すと、その人をブロックする画面へ。
    private func suggestion(_ person: JSONValue) -> some View {
        Button { searchFocused = false; model.chooseBlockResult(person) } label: {
            HStack(spacing: 12) {
                Group {
                    if let path = person.storageImage(), let photo = model.images[path] { Image(uiImage: photo).resizable().scaledToFill() }
                    else { Color(white: 0.88) }
                }.frame(width: BlockLayout.photoSide, height: BlockLayout.photoSide).clipShape(.rect(cornerRadius: BlockLayout.photoRadius))
                Text(verbatim: "@" + (person["name"].string ?? "")).font(ComponentStyle.rounded(18, .bold)).foregroundStyle(Color(white: 38/255)).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color(white: 196/255))
            }.padding(.leading, 14).padding(.trailing, 18).frame(height: BlockLayout.rowHeight)
                .background(.white, in: .rect(cornerRadius: BlockLayout.rowRadius)).contentShape(.rect)
        }.buttonStyle(SettingsRowStyle()).clipShape(.rect(cornerRadius: BlockLayout.rowRadius))
            .accessibilityLabel("@" + (person["name"].string ?? "")).accessibilityIdentifier("blocks.results.row")
    }
    private func blockedRow(_ person: JSONValue) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Button { model.openPerson(person) } label: {
                HStack(alignment: .center, spacing: 12) {
                    Group {
                        if let path = person.storageImage(), let photo = model.images[path] {
                            Image(uiImage: photo).resizable().scaledToFill()
                        } else { Color(white: 0.88) }
                    }.frame(width: BlockLayout.photoSide, height: BlockLayout.photoSide)
                        .clipShape(.rect(cornerRadius: BlockLayout.photoRadius))
                    Text(verbatim: SafetyPresentation.blockListName(person)).font(ComponentStyle.rounded(20, .bold)).foregroundStyle(Color(white: 38/255))
                        .lineLimit(1)
                }
            }.buttonStyle(.plain)
            Spacer(minLength: 0)
            SafetyButton(copy: Copy("txt.block.unblock"), tint: .green, width: BlockLayout.unblockWidth, height: BlockLayout.unblockHeight) {
                if let id = person["id"].string { model.askBlock(id: id, blocked: false) }
            }.accessibilityIdentifier("blocks.list.row.act.unblock")
        }.padding(.leading, 14).padding(.trailing, 18).frame(height: BlockLayout.rowHeight)
            .background(.white, in: .rect(cornerRadius: BlockLayout.rowRadius)).disabled(model.busy)
    }
}

private struct BlockPersonDetails: View {
    @Bindable var model: SafetyPresentation
    let person: JSONValue
    let blocked: Bool
    var searchResult = false
    var body: some View {
        VStack(spacing: 0) {
            SafetyPhoto(image: person.storageImage().flatMap { model.images[$0] })
                .overlay {
                    if searchResult { RoundedRectangle(cornerRadius: 30).stroke(.white, lineWidth: 8).padding(-4) }
                }
                .modifier(OptionalIdentifier(identifier: searchResult ? nil : "person.avatar"))
            Text(verbatim: "@" + (person["name"].string ?? "")).font(ComponentStyle.rounded(searchResult ? 27 : 25, .heavy))
                .frame(height: 34).padding(.top, 25)
                .modifier(OptionalIdentifier(identifier: searchResult ? nil : "person.name"))
            SafetyButton(copy: Copy(blocked ? "txt.block.unblock" : "txt.block.block"), tint: .red) {
                if let id = person["id"].string { model.askBlock(id: id, blocked: !blocked) }
            }.padding(.top, 79)
                .modifier(OptionalIdentifier(identifier: searchResult ? "blocks.results.row.act.block" : "person.act.block"))
            Button { model.openReport(.avatar(person)) } label: {
                CopyText(Copy("txt.report.report")).font(ComponentStyle.rounded(16, .semibold))
                    .foregroundStyle(Color(white: 158/255)).frame(height: 44, alignment: .top)
            }.padding(.top, 19).disabled(ReportTarget.avatar(person) == nil)
                .modifier(OptionalIdentifier(identifier: searchResult ? nil : "person.act.report"))
        }.modifier(OptionalIdentifier(identifier: searchResult ? "blocks.results.row" : nil))
    }
}

struct PersonScreen: View {
    @Bindable var model: SafetyPresentation
    var bottomBar: AnyView = AnyView(EmptyView())
    var body: some View {
        GeometryReader { safe in
            GeometryReader { geo in
                ZStack(alignment: .top) {
                    Color(white: 246/255)
                    VStack(spacing: 0) {
                        BlockHeader(back: model.closePerson)
                        if model.gone {
                            CopyText(Copy("txt.person.gone")).font(ComponentStyle.rounded(14, .semibold))
                                .foregroundStyle(Color(white: 158/255)).padding(.top, 290).accessibilityIdentifier("person.st.gone")
                        } else {
                            LoadContent(state: model.person, retry: { Task { await model.refreshPerson() } }) { value in
                                BlockPersonDetails(model: model, person: value["person"], blocked: value["blocked_by_me"].bool)
                            }.padding(.top, 149)
                        }
                        if let message = model.message, model.target == nil { CopyText(message).font(.footnote) }
                        Spacer(minLength: 0)
                        bottomBar
                    // sheet の中なので、上の角と引き手に戻るボタンが重ならないよう、sheet の角のボタンと同じだけ内側に置く（オーナーの指示 2026-12-09）。
                    }.padding(.top, 22)
                    BlockConfirmation(model: model)
                }.frame(width: geo.size.width, height: geo.size.height)
            }.ignoresSafeArea()
        }.preferredColorScheme(.light).accessibilityIdentifier("person")
            .task(id: model.personID) { await model.refreshPerson() }
    }
}
struct ReportScreen: View {
    @Bindable var model: SafetyPresentation
    var bottomBar: AnyView = AnyView(EmptyView())
    var body: some View {
        ZStack(alignment: .top) {
            Color(white: 246/255)
            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    SafetyBack(action: model.closeReport)
                    VStack(spacing: 0) {
                        CopyText(Copy("txt.report.title")).font(ComponentStyle.rounded(18, .medium)).frame(height: 34).accessibilityIdentifier("report.title")
                        if let target = model.target, target.path != nil {
                            CopyText(Copy(target.kind == "avatar" ? "txt.report.target_avatar" : "txt.report.target_street_icon")).font(ComponentStyle.rounded(12)).accessibilityIdentifier("report.act.target_image")
                        }
                    }.frame(maxWidth: .infinity).padding(.trailing, 48)
                }.padding(.horizontal, 23).padding(.top, ComponentStyle.screenTop)
                ScrollView {
                    VStack(spacing: 0) {
                        Group {
                            if let target = model.target, let path = target.image { SafetyPhoto(image: model.images[path]) }
                            else { Text(verbatim: model.target?.body ?? "").font(ComponentStyle.rounded(17)).frame(maxWidth: .infinity, alignment: .leading) }
                        }.frame(minHeight: 125).accessibilityIdentifier("report.target").padding(.top, 101)
                        VStack(spacing: 0) {
                            reason("spam", "txt.report.reason_spam").accessibilityIdentifier("report.act.reason.spam")
                            reason("harassment", "txt.report.reason_harassment").accessibilityIdentifier("report.act.reason.harassment")
                            reason("other", "txt.report.reason_other").accessibilityIdentifier("report.act.reason.other")
                        }.background(.white, in: .rect(cornerRadius: 24)).padding(.top, 31)
                        TextField(Copy("txt.report.description_placeholder").text, text: $model.description, axis: .vertical)
                            .font(ComponentStyle.rounded(17, .semibold)).padding(.horizontal, 18).frame(minHeight: 53).background(.white, in: .rect(cornerRadius: 27)).padding(.top, 22)
                            .accessibilityLabel(Copy("txt.report.description_placeholder").text).accessibilityIdentifier("report.act.description")
                        Group {
                            if let message = model.message {
                                CopyText(message).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.gray).multilineTextAlignment(.center)
                                    .modifier(OptionalIdentifier(identifier: model.reportState == "sent" ? "report.st.sent" : nil))
                                    .modifier(OptionalIdentifier(identifier: model.reportState == "failed" ? "report.st.failed" : nil))
                                    .modifier(OptionalIdentifier(identifier: model.reportState == "rate_limited" ? "report.st.rate_limited" : nil))
                            } else {
                                CopyText(Copy("txt.report.privacy_note")).font(ComponentStyle.rounded(12, .semibold)).foregroundStyle(.gray).accessibilityIdentifier("report.privacy_note")
                            }
                        }.frame(height: 66, alignment: model.message == nil ? .center : .top).padding(.top, 5)
                        SafetyButton(copy: Copy("txt.report.send")) { Task { await model.sendReport() } }.disabled(!model.canSend).opacity(model.reportState == "sent" ? 0.35 : 1).padding(.top, 13).accessibilityIdentifier("report.act.send")
                    }.padding(.horizontal, 25).padding(.bottom, 20).disabled(model.busy)
                }
                bottomBar
            }
        }.ignoresSafeArea().preferredColorScheme(.light).accessibilityIdentifier("report")
            .task { if let target = model.target { await model.image(target.image) } }
    }
    private func reason(_ value: String, _ key: String) -> some View {
        Button { model.reason = value } label: {
            HStack(spacing: 14) {
                Image(systemName: model.reason == value ? "largecircle.fill.circle" : "circle").font(.system(size: 20)).foregroundStyle(model.reason == value ? .blue : .gray)
                CopyText(Copy(key)).font(ComponentStyle.rounded(17, .semibold)); Spacer()
            }.padding(.horizontal, 18).frame(height: 51)
        }.buttonStyle(.plain).accessibilityLabel(Copy(key).text).accessibilityAddTraits(model.reason == value ? .isSelected : [])
    }
}
