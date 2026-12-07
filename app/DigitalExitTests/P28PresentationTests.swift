import Testing
import SwiftUI
@testable import DigitalExit

@MainActor struct P28PresentationTests {
    @Test func entrySwitchForwardsEachUserChange() {
        var calls = 0
        let coordinator = EntrySwitch(isOn: false, changed: { calls += 1 }).makeCoordinator()
        coordinator.valueChanged()
        #expect(calls == 1)
        coordinator.changed = { calls += 10 }
        coordinator.valueChanged()
        #expect(calls == 11)
    }
    @Test func tabBarReservesItsFullHeightOnBothBackgrounds() throws {
        for selected in [MemberTab.home, .map] {
            let image = try #require(ImageRenderer(content: TabBar(selected: selected, hasNotifications: false) { _ in }.frame(width: 393)).uiImage)
            #expect(image.size.height == ComponentStyle.tabHeight)
        }
    }
    @Test func ghostDotIsTheSameGrayInLightAndDark() {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let color = UIColor(GhostToggle.ghostColor).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            #expect(abs(red * 255 - 201) < 0.01)
            #expect(red == green && green == blue && alpha == 1)
        }
    }

    @Test func toastEntersFromAboveAndLeavesBelow() {
        #expect(ToastMotion.offset(appearing: true) < 0)
        #expect(ToastMotion.offset(appearing: false) > 0)
        #expect(abs(ToastMotion.offset(appearing: true)) == ToastMotion.distance)
        #expect(ToastMotion.offset(appearing: false) == ToastMotion.distance)
    }
    @Test func defaultStreetIconIsAnOriginalGraySystemSymbol() {
        #expect(DefaultStreetIcon.uiImage.isSymbolImage)
        #expect(DefaultStreetIcon.uiImage.renderingMode == .alwaysOriginal)
        #expect(DefaultStreetIcon.uiImage.size.width > 0)
    }
    @Test func defaultStreetIconRendersGrayInsteadOfBlack() throws {
        let renderer = ImageRenderer(content: DefaultStreetIconView().frame(width: 180, height: 180))
        let image = try #require(renderer.cgImage)
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8,
            bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.translateBy(x: -90, y: -45)
        context.draw(image, in: CGRect(x: 0, y: 0, width: 180, height: 180))
        #expect(pixel[3] == 255)
        #expect(pixel[0] > 0 && pixel[0] < 255)
        // Apple の標準グレーにはわずかに青みがある。
        #expect(abs(Int(pixel[0]) - Int(pixel[1])) <= 8)
        #expect(abs(Int(pixel[1]) - Int(pixel[2])) <= 8)
    }
    @Test func allDenshinLogosHaveTheSameVectorCanvas() throws {
        let owner = try #require(UIImage(named: "home-logo"))
        for name in ["map-logo", "auth-logo", "pin-logo"] {
            #expect(try #require(UIImage(named: name)).size == owner.size)
        }
    }

    @Test func sharedBubblePaddingAndTailKeepContentCentered() throws {
        let content = Color.clear.frame(width: 70, height: 21)
        let curved = try #require(ImageRenderer(content: CurvedBubble { content }).uiImage).size
        let triangle = try #require(ImageRenderer(content: TriangleBubble { content }).uiImage).size
        #expect(curved.width == 70 + 2 * BubbleStyle.curvedHorizontal)
        #expect(abs(curved.height - (21 + 2 * BubbleStyle.curvedVertical + BubbleTail.curved.height)) <= 1)
        #expect(triangle.width == 70 + 2 * BubbleStyle.triangleHorizontal)
        #expect(triangle.height == 21 + 2 * BubbleStyle.triangleVertical + BubbleTail.triangle.height)
    }
    @Test func pinLogoUsesVisibleTransparentArtwork() throws {
        let image = try #require(UIImage(named: "pin-logo"))
        #expect(image.size.width > 0 && image.size.height > 0)
        let rendered = try #require(ImageRenderer(content: PinBrandLogo().frame(width: 62, height: 24)).uiImage)
        #expect(rendered.size == CGSize(width: 62, height: 24))
    }
    @Test func bubbleHasOneClosedOutlineAndContinuousTail() {
        for tail in [BubbleTail.triangle, .curved] {
            let rect = CGRect(x: 0, y: 0, width: 151, height: 37 + tail.height)
            let path = BubbleShape(tail: tail).path(in: rect)
            var moves = 0, closes = 0
            path.cgPath.applyWithBlock { element in
                if element.pointee.type == .moveToPoint { moves += 1 }
                if element.pointee.type == .closeSubpath { closes += 1 }
            }
            #expect(moves == 1); #expect(closes == 1)
            let origin = tail.origin(in: rect)
            #expect(path.contains(CGPoint(x: origin.x, y: origin.y - 0.5)))
            #expect(path.contains(CGPoint(x: origin.x, y: origin.y + 0.5)))
            #expect(path.boundingRect.maxY > rect.height - tail.height)
            #expect(path.contains(CGPoint(x: rect.midX, y: 15)))
        }
    }
    @Test func bubbleOriginFollowsTranslationAndDynamicWidth() {
        for width: CGFloat in [80, 151, 300] {
            let rect = CGRect(x: 13, y: 17, width: width, height: 44)
            let origin = BubbleTail.triangle.origin(in: rect)
            #expect(origin.x == rect.midX)
            #expect(origin.y == rect.maxY - BubbleTail.triangle.height)
        }
        let narrow = BubbleTail.curved.origin(in: CGRect(x: 0, y: 0, width: 100, height: 45))
        let wide = BubbleTail.curved.origin(in: CGRect(x: 0, y: 0, width: 200, height: 45))
        #expect(narrow == wide)
    }
    @Test func oneLineToastHasNoExtraRetryHeight() throws {
        let plain = ImageRenderer(content: Toast(copy: Copy("txt.common.saved")).frame(width: 363))
        let retry = ImageRenderer(content: Toast(copy: Copy("txt.common.saved"), retry: {}).frame(width: 363))
        let plainSize = try #require(plain.uiImage).size
        let retrySize = try #require(retry.uiImage).size
        #expect(plainSize.height >= ToastStyle.minimumHeight)
        #expect(abs(plainSize.height - retrySize.height) <= 1)
    }
    @Test func toastDismissalAndNewNotice() {
        var presentation = ToastPresentation()
        let copy = Copy("txt.common.failed")
        #expect(presentation.isVisible(copy))
        presentation.dismiss(copy)
        #expect(!presentation.isVisible(copy))
        #expect(presentation.isVisible(Copy("txt.state.offline")))
        presentation.reset()
        #expect(presentation.isVisible(copy))
    }
    @Test func markerTailHasStraightEdgesAndSectionUsesCurves() {
        #expect(!BubbleTail.triangle.curved)
        for tail in [BubbleTail.curved] { #expect(tail.curved) }
        let path = BubbleShape().path(in: CGRect(x: 0, y: 0, width: 151, height: 48))
        // 直線の斜辺の中と外。以前の湾曲した尾を区別する。
        #expect(path.contains(CGPoint(x: 72, y: 42)))
        #expect(!path.contains(CGPoint(x: 79, y: 42)))
    }
    @Test func ownerTabAssetsExistForEverySelection() throws {
        for selected in MemberTab.allCases {
            let bar = TabBar(selected: selected, hasNotifications: false, onSelect: { _ in })
            for tab in MemberTab.allCases {
                let image = try #require(UIImage(named: bar.asset(tab)))
                #expect(image.size.width > 0 && image.size.height > 0)
                #expect(bar.asset(tab).hasSuffix("-selected") == (tab == selected))
            }
        }
    }
    @Test func markerPhotoKeepsOuterBounds() throws {
        let renderer = ImageRenderer(content: MarkerPhoto(photo: ComponentSamples.photo))
        let image = try #require(renderer.uiImage)
        #expect(image.size == CGSize(width: MarkerPhoto.outer, height: MarkerPhoto.outer))
        #expect(MarkerPhoto.inner < MarkerPhoto.outer)
    }
    @Test func allLoadStatesAndPreservedContent() {
        var state = LoadPresentation<[Int]>.loading
        #expect(state.stateKey == "st.loading")
        state.failed(); #expect(state.stateKey == "st.error"); #expect(state.value == nil)
        state = .ready([7, 3]); #expect(state.stateKey == "st.ready")
        state.failed(); #expect(state.stateKey == "st.offline"); #expect(state.value == [7, 3])
        state.failed(); #expect(state.value == [7, 3])
        state = .empty(Copy("txt.home.empty")); #expect(state.stateKey == "st.empty")
        state.failed(); #expect(state.stateKey == "st.offline")
        if case .offlineEmpty(let copy) = state { #expect(copy.key == "txt.home.empty") }
        else { Issue.record("Empty content was lost") }
    }
    @Test func offlineWriteDoesNotSendOrRetryAutomatically() {
        let state = WritePresentation(); var writes = 0
        state.perform(offline: true) { writes += 1 }
        #expect(writes == 0); #expect(state.message?.key == "txt.common.offline_write")
        #expect(state.message?.text == NSLocalizedString("txt.common.offline_write", comment: ""))
        state.perform(offline: false) { writes += 1 }
        #expect(writes == 1); #expect(state.message == nil)
    }
    @Test func dialogCancelDoesNotConfirm() {
        for destructive in [false, true] {
            var mutations = 0; var dismissed = false
            let dialog = ConfirmDialog(title: Copy("txt.exit.title"), detail: Copy("txt.exit.detail"), yes: Copy("txt.exit.confirm"), destructive: destructive,
                                       onConfirm: { mutations += 1 }, onCancel: { dismissed = true })
            dialog.onCancel(); #expect(mutations == 0); #expect(dismissed)
            dialog.onConfirm(); #expect(mutations == 1)
        }
    }
    @Test func selfPersonDoesNotOpenProfileAndWithdrawnUsesKey() {
        var opens = 0
        let photo = Image(systemName: "person")
        PersonChip(photo: photo, name: "sample", isSelf: true, onSelect: { opens += 1 }).select()
        #expect(opens == 0)
        let withdrawn = PersonChip(photo: photo, name: "sample", withdrawn: true, onSelect: { opens += 1 })
        #expect(withdrawn.label == Copy("txt.common.withdrawn_person").text)
        withdrawn.select(); #expect(opens == 1)
    }
    @Test func avatarOverflowUsesFigmaLimit() {
        let photos = Array(repeating: Image(systemName: "person"), count: ComponentStyle.avatarLimit + 2)
        #expect(AvatarStack(photos: photos, total: photos.count).more == 2)
        #expect(AvatarStack(photos: Array(photos.prefix(1)), total: 1).more == 0)
    }
    @Test func localizedCopyAndInterpolation() {
        for tab in MemberTab.allCases {
            #expect(tab.label.text != tab.label.key); #expect(!tab.label.text.isEmpty)
        }
        #expect(Copy("txt.err.daily_limit", "8").text.contains("8"))
        #expect(!Copy("txt.err.daily_limit", "8").text.contains("{0}"))
        #expect(Copy("txt.map.presence_label", "2").text.contains("2"))
        #expect(!Copy("txt.invite.limit", "7", "4").text.contains("{"))
    }
    @Test func tabsSelectAndOnlyMapIsDark() {
        let tabs = MemberTabs()
        for tab in MemberTab.allCases {
            let bar = TabBar(selected: tab, hasNotifications: false) { tabs.selected = $0 }
            bar.onSelect(tab); #expect(tabs.selected == tab); #expect(bar.dark == (tab == .map))
        }
    }
    @Test func badgeReflectsListAndRetainsFetchedListOnFailure() async {
        let state = SignalState()
        #expect(!MemberTabs.hasNotifications(state.notifications))
        state.fetchNotifications = { .object(["items": .array([])]) }
        await state.refreshNotifications(); #expect(!MemberTabs.hasNotifications(state.notifications))
        state.fetchNotifications = { .object(["items": .array([.object([:])])]) }
        await state.refreshNotifications(); #expect(MemberTabs.hasNotifications(state.notifications))
        state.fetchNotifications = { throw ClientFailure.offline }
        await state.refreshNotifications(); #expect(MemberTabs.hasNotifications(state.notifications))
    }
    @Test func pushSelectsInboxIncludingPendingTapAndRepeatedTaps() {
        let tabs = MemberTabs()
        let push = PushCoordinator(device: P28PushDevice(), api: P28API())
        tabs.receive(push); #expect(tabs.selected == .home)
        push.tapped(); tabs.receive(push); #expect(tabs.selected == .inbox)
        tabs.selected = .map; tabs.receive(push); #expect(tabs.selected == .map)
        push.tapped(); tabs.receive(push); #expect(tabs.selected == .inbox)
        let newlyMounted = MemberTabs(); newlyMounted.receive(push); #expect(newlyMounted.selected == .inbox)
    }
    @Test func toastRetryAndGhostSelectionAreCallerActions() {
        var retries = 0; var ghost = false
        let toast = Toast(copy: Copy("txt.common.failed"), retry: { retries += 1 })
        toast.retry?(); #expect(retries == 1)
        #expect(Toast(copy: Copy("txt.state.offline")).retry == nil)
        let toggle = GhostToggle(state: .public, currentGhost: false) { ghost = $0 }
        toggle.onSelect(true); #expect(ghost)
        GhostModeMenu(currentGhost: true, onSelect: { ghost = $0 }).onSelect(false); #expect(!ghost)
        for state in GhostAppearance.allCases { #expect(state.label.text != state.label.key) }
    }
}

@MainActor private final class P28PushDevice: PushDevice {
    func permission(request: Bool) async throws -> Bool { false }
    func register() async throws -> Data { Data() }
    func cancel() {}
}
private struct P28API: StreetCalling {
    func call(_ operation: String, payload: [String: JSONValue]) async throws -> JSONValue { .null }
}
