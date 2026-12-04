import SwiftUI

struct SafetyBack: View {
    var cancel = false
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: "chevron.left").font(.system(size: 22)).frame(width: 48, height: 48) }
            .buttonStyle(.plain).glassEffect(.regular, in: .circle).foregroundStyle(.black)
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
                    .buttonStyle(.plain).glassEffect(.regular.tint(tint), in: .capsule)
            } else {
                Button(action: action) { CopyText(copy).font(ComponentStyle.rounded(17, .semibold)).foregroundStyle(.white).frame(maxWidth: .infinity) }
                    .buttonStyle(.glassProminent).tint(tint).controlSize(.large).frame(width: width, height: height)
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
struct BlocksScreen: View {
    @Bindable var model: SafetyPresentation
    let back: () -> Void
    var bottomBar: AnyView
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                Color(white: 246/255)
                VStack(spacing: 0) {
                    HStack { SafetyBack(action: back).accessibilityIdentifier("blocks.act.back"); CopyText(Copy("txt.settings.blocks")).font(ComponentStyle.rounded(17, .semibold)).frame(maxWidth: .infinity) }.padding(.horizontal, -2).padding(.top, 62)
                    ScrollView {
                        if model.blocks.value?["people"].list.isEmpty == true {
                            VStack(spacing: 0) {
                                ExitArtwork(width: 264, height: 317).padding(.top, 106)
                                CopyText(Copy("txt.block.list_empty")).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.gray).frame(maxWidth: .infinity, alignment: .leading).offset(y: -8).accessibilityIdentifier("blocks.list.st.empty")
                            }
                        } else if model.blocks.value != nil {
                            LazyVStack { ForEach(Array((model.blocks.value?["people"].list ?? []).enumerated()), id: \.offset) { _, row in personRow(row, blocked: true).accessibilityIdentifier("blocks.list.row") } }.padding(.top, 44)
                        }
                        if model.blocks.stateKey == "st.loading" { ProgressView() }
                        if model.blocks.stateKey == "st.offline" { CopyText(Copy("txt.common.offline_read")).foregroundStyle(.gray) }
                        if model.blocks.stateKey == "st.error" {
                            VStack(spacing: 32) {
                                CopyText(Copy("txt.common.failed")).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.gray).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                                SafetyButton(copy: Copy("txt.common.retry")) { Task { await model.refreshBlocks(); await model.search() } }
                            }.padding(.top, 175)
                        }
                    }
                    ScrollView {
                        if model.results.value?["people"].list.isEmpty == true && !model.query.isEmpty {
                            CopyText(Copy("txt.block.not_found")).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.gray).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 29).accessibilityIdentifier("blocks.results.st.empty")
                        } else {
                            LazyVStack { ForEach(Array((model.results.value?["people"].list ?? []).enumerated()), id: \.offset) { _, row in personRow(row, blocked: false).accessibilityIdentifier("blocks.results.row") } }
                        }
                        if model.results.stateKey == "st.offline" { CopyText(Copy("txt.common.offline_read")).foregroundStyle(.gray) }
                    }.frame(maxHeight: 86)
                    HStack(spacing: 8) {
                        Text(verbatim: "@").foregroundStyle(.gray)
                        TextField(Copy("txt.block.search_placeholder").text, text: $model.query).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .accessibilityLabel(Copy("txt.block.search_placeholder").text).accessibilityIdentifier("blocks.act.search")
                    }.font(ComponentStyle.rounded(17, .semibold)).padding(.horizontal, 18).frame(height: 53).background(.white, in: .capsule).padding(.top, 1)
                    CopyText(Copy("txt.block.note")).font(ComponentStyle.rounded(12, .semibold)).foregroundStyle(.gray).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.vertical, 12).accessibilityIdentifier("blocks.note")
                    if let message = model.message { CopyText(message).font(.footnote) }
                    bottomBar.padding(.horizontal, -25)
                }.padding(.horizontal, 25).accessibilityIdentifier(model.blocksLoad.stateKey)
                BlockConfirmation(model: model)
            }.frame(width: geo.size.width, height: geo.size.height)
        }.ignoresSafeArea().preferredColorScheme(.light).accessibilityIdentifier("blocks")
            .task { await model.refreshBlocks(); await model.search() }
            .task(id: model.query) { await model.search() }
    }
    private func personRow(_ person: JSONValue, blocked: Bool) -> some View {
        HStack {
            PersonChip(photo: person["avatar_path"].string.flatMap { model.images[$0] }.map { Image(uiImage: $0) } ?? Image(uiImage: UIImage()),
                name: person["name"].string ?? "", withdrawn: person["withdrawn"].bool, nameColor: .black, onSelect: { model.openPerson(person) })
            Spacer()
            SafetyButton(copy: Copy(blocked ? "txt.block.unblock" : "txt.block.block"), tint: blocked ? .green : .red, width: blocked ? 68 : 92, height: 38) {
                if let id = person["id"].string { model.askBlock(id: id, blocked: !blocked) }
            }.modifier(OptionalIdentifier(identifier: blocked ? "blocks.list.row.act.unblock" : "blocks.results.row.act.block"))
        }.padding(.horizontal, 13).frame(height: 74).background(.white, in: .rect(cornerRadius: 24)).disabled(model.busy)
    }
}
struct PersonScreen: View {
    @Bindable var model: SafetyPresentation
    var bottomBar: AnyView = AnyView(EmptyView())
    var body: some View {
        ZStack(alignment: .top) {
            Color(white: 246/255)
            VStack(spacing: 0) {
                HStack { SafetyBack(action: model.closePerson); Spacer() }.padding(.horizontal, 23).padding(.top, 62)
                if model.gone { CopyText(Copy("txt.person.gone")).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.gray).padding(.top, 290).accessibilityIdentifier("person.st.gone") }
                else {
                    LoadContent(state: model.person, retry: { Task { await model.refreshPerson() } }) { value in
                        VStack(spacing: 0) {
                            SafetyPhoto(image: value["person"]["avatar_path"].string.flatMap { model.images[$0] }).accessibilityIdentifier("person.avatar")
                            Text(verbatim: "@" + (value["person"]["name"].string ?? "")).font(ComponentStyle.rounded(27, .heavy)).padding(.top, 25).accessibilityIdentifier("person.name")
                            SafetyButton(copy: Copy(value["blocked_by_me"].bool ? "txt.block.unblock" : "txt.block.block"), tint: .red) {
                                if let id = model.personID { model.askBlock(id: id, blocked: !value["blocked_by_me"].bool) }
                            }.padding(.top, 80).accessibilityIdentifier("person.act.block")
                            Button { model.openReport(.avatar(value["person"])) } label: { CopyText(Copy("txt.report.report")).font(ComponentStyle.rounded(16, .semibold)).foregroundStyle(.gray).frame(height: 44) }
                                .padding(.top, 9).disabled(ReportTarget.avatar(value["person"]) == nil).accessibilityIdentifier("person.act.report")
                        }
                    }.padding(.top, 149)
                }
                if let message = model.message, model.target == nil { CopyText(message).font(.footnote) }
                Spacer(minLength: 0); bottomBar
            }
            BlockConfirmation(model: model)
        }.ignoresSafeArea().preferredColorScheme(.light).accessibilityIdentifier("person").task(id: model.personID) { await model.refreshPerson() }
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
                }.padding(.horizontal, 23).padding(.top, 62)
                ScrollView {
                    VStack(spacing: 0) {
                        Group {
                            if let target = model.target, let path = target.path { SafetyPhoto(image: model.images[path]) }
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
            .task { if let target = model.target { await model.image(target.path, bucket: target.kind == "street_icon" ? "street-icons" : "avatars") } }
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
