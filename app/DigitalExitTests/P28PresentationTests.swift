import Testing
import SwiftUI
@testable import DigitalExit

@MainActor struct P28PresentationTests {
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
