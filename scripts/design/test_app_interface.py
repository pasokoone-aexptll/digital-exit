#!/usr/bin/env python3
"""実装済み範囲を正本と照合。画面追加時は SCOPES とソースの範囲を広げる。"""
from pathlib import Path
import re
import unittest
from interface_map import read_model, ROOT

SCOPES = ('op_home.', 'op_members.', 'op_member.', 'op_reports.', 'op_report.', 'op_invites.', 'op_stickers.', 'op_sticker_new.', 'op_place.', 'op_sticker.', 'op_filter.', 'op_policy.', 'blocks.', 'account.', 'person.', 'report.', 'settings.', 'profile_edit.', 'street_icon.', 'invite.', 'inbox.', 'inbox_detail.', 'home.', 'pin.', 'pin_joined.', 'pin_edit.', 'pin_place.', 'cmp.', 'tab.', 'launch.', 'welcome.', 'auth_email.', 'auth_code.', 'review_login.', 'blocked_access.', 'consent.', 'withdraw.', 'invite_scan.', 'invite_checking.', 'setup_name.', 'setup_avatar.', 'setup_icon.', 'welcome_done.', 'map.', 'entry.')
SOURCES = ROOT / 'app/DigitalExit/UI'

class AppInterfaceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.model = read_model()
        cls.source = '\n'.join(p.read_text() for p in SOURCES.glob('*.swift'))
        cls.strings = dict(re.findall(r'^"([^"]+)" = "(.*)";', (ROOT/'app/DigitalExit/ja.lproj/Localizable.strings').read_text(), re.M))

    def test_pin_toast_uses_fixed_map_host_outside_sheet(self):
        pin = (SOURCES / 'PinScreens.swift').read_text()
        overlay = pin.split('struct PinOverlay: View {')[1].split('struct PinClose: View {')[0]
        self.assertIn('@Environment(\\.mapToast)', overlay)
        self.assertIn('.onChange(of: model.mapNotice, initial: true) { _, notice in mapToast(notice) }', overlay)
        self.assertIn('.onDisappear { mapToast(nil) }', overlay)
        self.assertNotRegex(pin.split('struct PinOverlay: View {')[1], r'\b(?:PinMapToast|Toast)\(')
        self.assertNotIn('PinMapToast', self.source)
        host = (SOURCES / 'MapScreen.swift').read_text()
        self.assertLess(host.index('PinOverlay(model:'), host.index('if let toast {'))
        self.assertIn('.padding(.top, max(geometry.safeAreaInsets.top + 58, 118))', host)
        self.assertIn('pins?.dismissMapNotice(); model.overlayToast = nil', host)

    def test_owner_answer_copy_and_toast(self):
        toast = (SOURCES / 'Components.swift').read_text().split('struct Toast: View {')[1].split('struct ConfirmDialog')[0]
        self.assertIn('.foregroundStyle(.white.opacity(0.78))', toast)
        self.assertNotIn('Color(white: 0.100473)', toast)
        profile = (SOURCES / 'SettingsScreens.swift').read_text()
        self.assertIn('TextField(Copy("txt.profile.name_placeholder").text, text: $model.name', profile)
        pin = (SOURCES / 'PinScreens.swift').read_text()
        self.assertEqual(pin.count('CopyText(Copy("txt.pin.number_label"))'), 2)
        self.assertEqual(self.strings['txt.pin.number_label'], '数値')

    def test_implemented_identifiers_equal_spec_scope(self):
        expected = {r['key'] for r in self.model['rows'] if r['key'].startswith(SCOPES)}
        # tab キーは共通部品の中身の列にある。
        expected.update({'op_home', 'op_members', 'op_member', 'op_reports', 'op_report', 'op_invites', 'op_stickers', 'op_sticker_new', 'op_place', 'op_sticker', 'op_filter', 'op_policy', 'blocks', 'account', 'person', 'report', 'settings', 'profile_edit', 'street_icon', 'invite', 'inbox', 'inbox_detail', 'home', 'pin', 'pin_joined', 'pin_edit', 'pin_place', 'map', 'entry', 'exit_dialog', 'launch', 'welcome', 'auth_email', 'auth_code', 'review_login', 'blocked_access', 'consent', 'withdraw', 'invite_scan', 'invite_checking', 'setup_name', 'setup_avatar', 'setup_icon', 'welcome_done'})
        expected.update(re.findall(r'`(tab\.[a-z]+)`', next(r['meaning'] for r in self.model['rows'] if r['key']=='cmp.tab_bar')))
        actual = set(re.findall(r'accessibilityIdentifier\("([^"]+)"\)', self.source))
        actual.update(re.findall(r'(?:\?|:)\s*"([a-z_]+(?:\.[a-z0-9_]+)*)"', '\n'.join(re.findall(r'OptionalIdentifier\(identifier:([^\n]+)', self.source))))
        for enum in ['MemberTab', 'GhostAppearance', 'HomeSection', 'PinMain']:
            body = re.search(r'enum '+enum+r'\b.*?var identifier: String \{(.*?)\n    \}', self.source, re.S)[1]
            actual.update(re.findall(r'"([^"]+)"', body))
        actual.update(re.findall(r'StandardSheet[^\n]*?identifier: [^\n]*? : "([a-z0-9_.]+)"', self.source))
        actual.update(re.findall(r'identifier: (?:[^\n]*?\? )?"((?:pin|home|entry)[a-z0-9_.]*)"', self.source))
        empty = re.search(r'var emptyIdentifier: String \{(.*?)\n    \}', self.source, re.S)[1]
        actual.update(re.findall(r'"([^"]+)"', empty))
        self.assertEqual(expected, actual)
        # 固定の識別子と、型から渡す識別子の双方を調べる。
        literal_ids = re.findall(r'accessibilityIdentifier\("([^"]+)"\)', self.source)
        self.assertTrue(set(literal_ids) <= expected)
        for expression in re.findall(r'accessibilityIdentifier\(([^)]+)\)', self.source):
            self.assertTrue(expression.startswith('"') or expression in {'identifier','state.identifier','tab.identifier','state.stateKey','model.load.stateKey','section.identifier','section.emptyIdentifier','model.main.identifier','model.homeLoad.stateKey','model.detailLoad.stateKey','model.blocksLoad.stateKey'})

    def test_copy_keys_exist_and_no_inline_japanese(self):
        keys = set(re.findall(r'"(txt\.[a-z0-9_.]+)"', self.source))
        self.assertTrue(keys <= self.strings.keys(), keys - self.strings.keys())
        # Debug のサーバーデータ見本は固定文言ではない。ファイル全体の Debug ガードも確認する。
        samples = [SOURCES / 'OperatorSamples.swift', SOURCES / 'SafetySamples.swift', SOURCES / 'MapSamples.swift', SOURCES / 'ChatSamples.swift', SOURCES / 'PinSamples.swift', SOURCES / 'InboxSamples.swift', SOURCES / 'SettingsSamples.swift']
        for sample in samples:
            self.assertTrue(sample.read_text().startswith('#if DEBUG\n'))
            self.assertTrue(sample.read_text().rstrip().endswith('#endif'))
        production_source = '\n'.join(p.read_text() for p in SOURCES.glob('*.swift') if p not in samples)
        for text in re.findall(r'"((?:[^"\\]|\\.)*)"', production_source):
            self.assertFalse(re.search(r'[ぁ-んァ-ヶ一-龠]', text), text)

    def test_localized_words_equal_canonical_table(self):
        text=(ROOT/'spec/05-screens.md').read_text()
        for key,value in self.strings.items():
            if key.startswith('txt.tab.'): continue
            grouped = {
                'txt.invite.state_usable': '未使用', 'txt.invite.state_expired': '期限切れ', 'txt.invite.state_used': '登録済み', 'txt.invite.state_revoked': '削除済み',
                'txt.pin.state_planned': '参加予定', 'txt.pin.state_arrived': '現地にいます',
                'txt.consent.age_under13': '13 歳未満', 'txt.consent.age_13_17': '13 ～ 17 歳',
                'txt.consent.age_18_plus': '18 歳以上', 'txt.consent.read_terms': '利用規約を読む',
                'txt.consent.read_privacy': 'プライバシーポリシーを読む'}
            if key in grouped:
                self.assertEqual(value, grouped[key])
                self.assertIn(grouped[key], text)
                continue
            rows=[line for line in text.splitlines() if '`'+key+'`' in line]
            self.assertTrue(rows, key)
            candidates=[]
            for line in rows:
                cells=[c.strip() for c in line.strip('|').split('|')]
                for i,c in enumerate(cells[:-1]):
                    if c=='`'+key+'`':
                        index=[0]
                        def replace(m):
                            n=index[0];index[0]+=1;return '{'+str(n)+'}'
                        candidates.append(re.sub(r'（(?:数|人数|日時|時間|分|日数|桁|秒|名前|最小|最大|回数|年-月-日)）',replace,cells[i+1]))
            self.assertIn(value,candidates,key)

    def test_safety_connections_reuse_core_and_target_data(self):
        tabs = (SOURCES/'TabContainer.swift').read_text()
        screens = (SOURCES/'SettingsScreens.swift').read_text()
        for target in ['blocks', 'account']:
            self.assertIn('openSafety("'+target+'")', screens)
        for item in ['BlocksScreen(', 'AccountScreen(', 'WithdrawScreen(', 'session.auth.changeEmail', 'session.auth.verifyEmailChange', '.environment(\\.safety, safety)']:
            self.assertIn(item, tabs)
        self.assertIn('safety?.openReport(.message(message))', (SOURCES/'ChatPanel.swift').read_text())
        self.assertIn('safety?.openReport(.pin(pin))', (SOURCES/'PinScreens.swift').read_text())
        self.assertIn('safety?.openReport(.icon(member))', (SOURCES/'MapScreen.swift').read_text())
        self.assertIn('safety?.openPerson(person)', (SOURCES/'Components.swift').read_text())
        self.assertIn('settings.confirmLogout()', (SOURCES/'AccountScreen.swift').read_text())

    def test_operator_gate_core_map_and_accessible_actions(self):
        tabs = (SOURCES/'TabContainer.swift').read_text()
        screens = (SOURCES/'OperatorScreens.swift').read_text()
        model = (SOURCES/'OperatorPresentation.swift').read_text()
        self.assertIn('openOperator()', (SOURCES/'SettingsScreens.swift').read_text())
        self.assertIn('operations.visible, session?.router.account?.isOperator == true', tabs)
        self.assertIn('commands.submit(kind: .stickerCreate', tabs)
        self.assertIn('writer: { session.stickerWriter }', tabs)
        self.assertIn('await writer.write(row)', model)
        self.assertIn('PlacementMap(camera:', screens)
        self.assertIn('PlacementMap(camera:', (SOURCES/'PinScreens.swift').read_text())
        self.assertIn('ConfirmDialog(', screens)
        self.assertIn('onCancel: model.cancelConfirm', screens)
        self.assertIn('.accessibilityLabel(copy.map', screens)

    def test_settings_connections_and_shared_photo(self):
        tabs = (SOURCES/'TabContainer.swift').read_text()
        model = (SOURCES/'SettingsPresentation.swift').read_text()
        screens = (SOURCES/'SettingsScreens.swift').read_text()
        self.assertIn('settings?.open(.invite, from: .home)', tabs)
        self.assertIn('hiddenImages.contains(.avatar)', tabs)
        self.assertIn('commands.submit(kind: .inviteCreate', tabs)
        self.assertIn('logout: { try await session.logout() }', tabs)
        self.assertIn('SquarePhotoPicker', screens)
        self.assertIn('OnboardingPhoto.jpeg(selected.get())', model)
        self.assertIn('if isOperator', screens)
        self.assertIn('policy?[kind + "_url"]', model)
        for key in ['txt.common.back', 'txt.common.save', 'txt.profile.name_placeholder']:
            self.assertIn('.accessibilityLabel(Copy("'+key+'").text)', screens)

    def test_auth_action_accessibility_labels(self):
        screens = (SOURCES/'AuthScreens.swift').read_text()
        # 共通ボタンのラベルは文言キーから。アイコン・文字だけの操作にも個別に付ける。
        self.assertIn('.accessibilityLabel(copy.text)', screens)
        for key in ['txt.common.back', 'txt.auth.review_entry', 'txt.auth.change_email']:
            self.assertIn('.accessibilityLabel(Copy("'+key+'").text)', screens)
        self.assertIn('.accessibilityIdentifier("auth_code.act.code")', screens)

    def test_onboarding_actions_have_copy_labels_and_native_crop(self):
        screens = (SOURCES/'OnboardingScreens.swift').read_text()
        for key in ['txt.profile.name_placeholder', 'txt.profile.pick_photo', 'txt.consent.agree_label', 'txt.consent.guardian']:
            self.assertIn('.accessibilityLabel(Copy("'+key+'").text)', screens)
        self.assertIn('.accessibilityLabel(copy.text)', screens)
        picker = (SOURCES/'OnboardingPhoto.swift').read_text()
        self.assertIn('picker.allowsEditing = true', picker)
        self.assertIn('info[.editedImage]', picker)
        self.assertNotIn('info[.originalImage]', picker)
        self.assertFalse((ROOT/'app/DigitalExit/Temp').exists())
        self.assertFalse((ROOT/'app/DigitalExitTests/Core/P22TempTests.swift').exists())

    def test_pin_connections_and_accessible_actions(self):
        screens=(SOURCES/'PinScreens.swift').read_text()
        tabs=(SOURCES/'TabContainer.swift').read_text()
        map_screen=(SOURCES/'MapScreen.swift').read_text()
        for key in ['txt.common.close', 'txt.common.back', 'txt.pin.create_title']:
            self.assertIn(key, screens)
        self.assertIn('.accessibilityLabel(model.main.copy.text)', screens)
        self.assertIn('.onTapGesture(perform: open)', screens)
        self.assertIn('selection = .map; Task { await pins.beginCreate() }', tabs)
        self.assertIn('selection = .map; Task { await pins.open(pin) }', tabs)
        self.assertIn('session.openedHome()', tabs)
        self.assertIn('.environment(\\.mapTouchDown, model.touchDown)', map_screen)
        self.assertIn('MapObjectButtonStyle()', (SOURCES/'Components.swift').read_text())
        self.assertIn('state.update(value, feedback: feedback)', map_screen)
        self.assertIn('await pins?.open(PinRecord(value: pin))', map_screen)

    def test_inbox_connections_and_accessibility(self):
        screens=(SOURCES/'InboxScreens.swift').read_text()
        tabs=(SOURCES/'TabContainer.swift').read_text()
        presentation=(SOURCES/'Presentation.swift').read_text()
        self.assertIn('LiveInboxScreen(session: session, pins: pins, selection: $selection)', tabs)
        self.assertIn('await model.refresh()', screens)
        self.assertIn('session.signals.notificationRevision', screens)
        self.assertIn('selection = .map; await pins?.open(pin)', screens)
        self.assertIn('chat: { selection = .map }', screens)
        self.assertIn('tabs.receive(push)', presentation)
        self.assertIn('.accessibilityLabel(Copy("txt.common.back").text)', screens)
        for key in ['txt.inbox.enable_push', 'txt.inbox.open_target', 'txt.inbox.ack']:
            self.assertIn('Copy("'+key+'")', screens)
        self.assertIn('InboxHeadingPositions.self', screens)
        self.assertIn('dayHeading(day).offset(x: 170, y: 13)', screens)

    def test_owner_inbox_card_and_invite_history(self):
        inbox = (SOURCES/'InboxScreens.swift').read_text()
        card = inbox.split('struct InboxPushCard: View {')[1]
        for part in ['bell.badge.fill', 'txt.inbox.enable_push', 'txt.inbox.enable_push_button', 'await push.enable()', '.disabled(push.working)']:
            self.assertIn(part, card)
        settings = (SOURCES/'SettingsScreens.swift').read_text()
        row = settings.split('func historyRow(')[1].split('private var status:')[0]
        self.assertNotIn('PersonChip', row)
        self.assertNotIn('created_at', row)
        self.assertNotIn('invite.history.row.date', settings)
        self.assertIn('List {', settings)
        self.assertIn('.swipeActions(edge: .trailing, allowsFullSwipe: false)', settings)
        self.assertIn('model.askRevoke(row)', settings)
        self.assertIn('ConfirmDialog(', settings)
        self.assertIn('.disabled(model.issueDisabled)', settings)
        self.assertIn('model.limited ? model.limitCopy', settings)

    def test_components_do_not_fetch_or_navigate(self):
        source=(SOURCES/'Components.swift').read_text()
        for forbidden in ['URLSession','StreetClient','NavigationLink','AccountRouter','AsyncImage']:
            self.assertNotIn(forbidden,source)

if __name__=='__main__': unittest.main()
