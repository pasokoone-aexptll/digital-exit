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
        self.assertIn('max(geometry.safeAreaInsets.top + 58, 118))', host)
        self.assertIn('pins?.dismissMapNotice(); model.overlayToast = nil', host)
    def test_bubbles_use_only_two_shared_components(self):
        components = (SOURCES / 'Components.swift').read_text()
        for path in SOURCES.glob('*.swift'):
            source = path.read_text()
            self.assertNotIn('pin-recruiting-tail', source)
            if path.name != 'Components.swift':
                self.assertNotIn('bubbleSurface(', source)
                self.assertNotIn('BubbleShape(', source)
                self.assertNotIn('BubbleTail(', source)
        self.assertEqual(components.count('.bubbleSurface('), 2)
        self.assertEqual(components.count('= BubbleTail('), 2)
        for name in ('CurvedBubble', 'TriangleBubble'):
            body = components.split('struct ' + name + '<')[1].split('\n}')[0]
            self.assertIn('.padding(.horizontal, BubbleStyle.', body)
            self.assertIn('.padding(.vertical, BubbleStyle.', body)
            # 項目7：カーブの尾の吹き出しには影を付けない（オーナーの指摘）。三角の尾は今のまま。
            (self.assertNotIn if name == 'CurvedBubble' else self.assertIn)('shadow: true', body)
        # 入街の sheet をやめたので、MapScreen に吹き出しはない（オーナーの決定 2026-12-08）。
        expected = {'PinScreens.swift': (2, 0), 'MapScreen.swift': (0, 0),
                    'InboxScreens.swift': (1, 0), 'SettingsScreens.swift': (2, 0)}  # 気配の吹き出しは丸い尾（モック7 city pool icon）
        for filename, counts in expected.items():
            source = (SOURCES / filename).read_text()
            self.assertEqual(len(re.findall(r'CurvedBubble(?:\([^)]*\))? \{', source)), counts[0])
            self.assertEqual(source.count('TriangleBubble('), counts[1])
        self.assertNotIn('PinBadge().scaleEffect', (SOURCES / 'PinScreens.swift').read_text())

    def test_inbox_time_and_rows_have_single_ten_point_gap(self):
        source = (SOURCES / 'InboxScreens.swift').read_text()
        row = source.split('struct InboxRow: View {')[1].split('struct InboxDetail')[0]
        self.assertIn('spacing: InboxStyle.timeSpacing', row)
        self.assertNotIn('.padding(', row)
        self.assertNotIn('item.isPin ? 5', row)
        # 行の間を広く、行の中を狭く（オーナーの指示 2026-12-08）。
        self.assertIn('static let rowSpacing: CGFloat = 30', source)
        self.assertIn('static let timeSpacing: CGFloat = 6', source)
        self.assertEqual(source.count('.padding(.bottom, InboxStyle.rowSpacing)'), 1)
        self.assertIn('ForEach(model.days())', source)
        heading = source.split('CurvedBubble {')[1].split('.accessibilityIdentifier("inbox.title")')[0]
        self.assertNotIn('.padding(', heading)
        self.assertNotIn('.frame(', heading)

    def test_toast_retry_replaces_close(self):
        toast = (SOURCES / 'Components.swift').read_text().split('struct Toast: View {')[1].split('struct ConfirmDialog')[0]
        self.assertRegex(toast, r'if let retry \{[\s\S]*?\} else \{\s*(?:Button\(role: \.close\)|CloseButton)')
        self.assertEqual(toast.count('Button(') + toast.count('CloseButton {'), 2)
        self.assertEqual(toast.count('.buttonBorderShape(.circle).controlSize(.mini)'), 2)

    def test_pin_heading_uses_original_mask_artwork(self):
        components = (SOURCES / 'Components.swift').read_text()
        logo = components.split('struct PinBrandLogo: View {')[1]
        self.assertIn('.renderingMode(.original)', logo)
        self.assertIn('.opacity(0.65)', logo)
        self.assertNotIn('.foregroundStyle', logo)
        pin = (SOURCES / 'PinScreens.swift').read_text()
        # 詳細・作成編集・参加の見出しは共通の PinSheetTitle（ロゴの大きさは1か所）。
        self.assertEqual(pin.count('PinBrandLogo().frame(width: 62 + 4.43 * 2, height: 21 + 4.43 * 2)'), 1)
        self.assertEqual(pin.count('PinSheetTitle(text:'), 3)
        self.assertNotIn('SheetPinLogo()', pin)
        asset = (ROOT / 'app/DigitalExit/Assets.xcassets/pin-logo.imageset/c2506.svg').read_text()
        self.assertIn('<mask id="outlineCutout"', asset)
        self.assertIn('mask="url(#outlineCutout)"', asset)
        self.assertNotIn('#575C6D', asset)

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
        actual.update(re.findall(r'MapStateIdentifier\(identifier: (?:[^\n]*?\? )?"([a-z0-9_.]+)"', self.source))
        actual.update(re.findall(r'\.accessibilityIdentifier = "([^"]+)"', self.source))
        # UI テストだけが使う目印（仕様の行ではない）。
        actual -= {'pin.arrived.first', 'pin.arrived.heading', 'pin.planned.first', 'pin.planned.heading', 'pin_place.drag_handle', 'ui-test.gesture-trace', 'sample.chat.incoming'}
        actual = {k for k in actual if not k.startswith('fixture.')}
        empty = re.search(r'var emptyIdentifier: String \{(.*?)\n    \}', self.source, re.S)[1]
        actual.update(re.findall(r'"([^"]+)"', empty))
        self.assertEqual(expected, actual)
        # 固定の識別子と、型から渡す識別子の双方を調べる。
        literal_ids = re.findall(r'accessibilityIdentifier\("([^"]+)"\)', self.source)
        self.assertTrue({k for k in literal_ids if not k.startswith('fixture.')} - {'pin.arrived.first', 'pin.arrived.heading', 'pin.planned.first', 'pin.planned.heading', 'pin_place.drag_handle', 'ui-test.gesture-trace', 'sample.chat.incoming'} <= expected)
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

    def test_app_has_no_diagnostic_logging(self):
        app = SOURCES.parent
        log_call = re.compile(r'\b(?:print|debugPrint|dump|NSLog|os_log|os_signpost|Logger|OSLog)\s*\(')
        for path in app.rglob('*.swift'):
            with self.subTest(file=path.relative_to(app)):
                self.assertNotRegex(path.read_text(), log_call)

    def test_tab_buttons_use_copy_as_accessibility_labels(self):
        components = (SOURCES / 'Components.swift').read_text()
        presentation = (SOURCES / 'Presentation.swift').read_text()
        self.assertIn('.accessibilityLabel(tab.label.text)', components)
        for tab in ('home', 'map', 'inbox', 'settings'):
            with self.subTest(tab=tab):
                key = f'txt.tab.{tab}'
                self.assertIn(f'case .{tab}: Copy("{key}")', presentation)
                self.assertTrue(self.strings[key])

    def test_map_shows_chat_without_an_entry_gate(self):
        screen = (SOURCES / 'MapScreen.swift').read_text()
        self.assertRegex(screen, r'if let chat, pins\?\.surface != \.place \{\s*ChatPanel\(model: chat\)')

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
            for line in text.splitlines():
                if not line.startswith('| `txt.op.'): continue
                cells = line.strip('|').split('|')
                keys = re.findall(r'`([^`]+)`', cells[0])
                values = cells[1].strip().split(' / ')
                for item, grouped_value in zip(keys, values):
                    if item.startswith('_'): item = keys[0].rsplit('_', 1)[0] + item
                    if len(keys) > 1: grouped[item] = grouped_value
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
        self.assertIn('Map(position: $camera)', screens)
        self.assertIn('PlacementMap(camera:', (SOURCES/'PinScreens.swift').read_text())
        self.assertIn('.alert(', screens)
        self.assertIn('action: model.cancelConfirm', screens)
        for component in ['NavigationStack', 'List {', 'Form {', 'Section', '.swipeActions(', '.searchable(', 'DatePicker(', 'ContentUnavailableView(']:
            self.assertIn(component, screens)
        for removed in ['ConfirmDialog(', 'ComponentStyle', 'PersonChip(', '.act.reason', 'txt.op.reason_placeholder', 'txt.op.write_reason', '.disabled(']:
            self.assertNotIn(removed, screens)
        self.assertNotRegex(screens, r'(?:Text|Button|Toggle|DatePicker)\(\"op_')
        self.assertNotIn('?? key', screens)
        self.assertNotIn('model.screen.rawValue', screens)

    def test_sticker_delete_is_last_native_destructive_row(self):
        screens = (SOURCES/'OperatorScreens.swift').read_text()
        detail = screens.split('private var sticker: some View {', 1)[1].split('struct OperatorPlace:', 1)[0]
        self.assertIn('List {', detail)
        self.assertIn('Button(Copy("txt.op.sticker_delete").text, role: .destructive, action: model.askStickerDelete)', detail)
        self.assertGreater(detail.index('op_sticker.act.delete'), detail.index('op_sticker.act.suspend'))
        self.assertNotIn('stickerActions.contains', detail[detail.index('status'):])
        self.assertIn('.alert(', screens)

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
        screens = (SOURCES/'AuthScreens.swift').read_text() + (SOURCES/'AuthStage.swift').read_text()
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
        for key in ['txt.common.close', 'txt.pin.create_title']:  # 場所選びの戻るは仕様から消えた
            self.assertIn(key, screens)
        self.assertIn('.accessibilityLabel(model.main.copy.text)', screens)
        # 行ぜんたいを1つのボタンにし、押した感触を出す（オーナーの指示 2026-12-08）。
        self.assertRegex(screens, r'\}\.buttonStyle\(PressFeedback\(scale: 1\.06\)\)[\s\S]{0,400}?\.accessibilityIdentifier\("home\.pins\.row\.act\.open"\)')
        # 地図へ移る前に sheet の状態を決め、移る動きと sheet を同時に出す（オーナーの指示 2026-12-08）。
        self.assertIn('let ready = pins.prepareCreate(); selection = .map; if ready { Task { await pins.loadCreate() } }', tabs)
        self.assertIn('let ready = pins.prepareOpen(pin); selection = .map; if ready { Task { await pins.refreshDetail() } }', tabs)
        self.assertIn('session.openedHome()', tabs)
        self.assertIn('.environment(\\.mapTouchDown, model.touchDown)', map_screen)
        self.assertIn('MapObjectButtonStyle()', (SOURCES/'Components.swift').read_text())
        self.assertIn('state.update(value, feedback: feedback)', map_screen)
        self.assertIn('await pins?.open(PinRecord(value: pin))', map_screen)

    def test_inbox_connections_and_accessibility(self):
        screens=(SOURCES/'InboxScreens.swift').read_text()
        tabs=(SOURCES/'TabContainer.swift').read_text()
        presentation=(SOURCES/'Presentation.swift').read_text()
        self.assertIn('LiveInboxScreen(session: session, pins: pins, selection: $selection, bottomBar: space, reselect: reselect)', tabs)
        self.assertIn('await model.refresh()', screens)
        self.assertIn('session.signals.notificationRevision', screens)
        self.assertIn('selection = .map; await pins?.open(pin)', screens)
        self.assertIn('chat: { selection = .map }', screens)
        self.assertIn('tabs.receive(push)', presentation)
        self.assertIn('.accessibilityLabel(Copy("txt.common.back").text)', screens)
        for key in ['txt.inbox.enable_push', 'txt.inbox.open_target', 'txt.inbox.ack']:
            self.assertIn('Copy("'+key+'")', screens)
        self.assertIn('onScrollGeometryChange', screens)  # 日付の見出しはスクロールの量で動かす（設定の名前と同じ）
        self.assertIn('static let pinnedOrigin = CGPoint(x: TabHeaderStyle.side + 147, y: TabHeaderStyle.top(safeTop: ComponentStyle.homeButton ? 20 : 0) + 4)', screens)

    def test_owner_inbox_card_and_invite_history(self):
        inbox = (SOURCES/'InboxScreens.swift').read_text()
        card = inbox.split('struct InboxPushCard: View {')[1]
        for part in ['bell.badge.fill', 'txt.inbox.enable_push', 'txt.inbox.enable_push_button', 'await push.enable()', '.disabled(push.working)']:
            self.assertIn(part, card)
        settings = (SOURCES/'SettingsScreens.swift').read_text()
        # 招待の履歴は出さない（オーナーの決定 2026-12-08）。
        self.assertNotIn('func historyRow(', settings)
        self.assertNotIn('invite.history', settings)
        self.assertIn('ConfirmDialog(', settings)
        self.assertIn('.disabled(model.issueDisabled)', settings)
        self.assertIn('model.limited ? model.limitCopy', settings)

    def test_components_do_not_fetch_or_navigate(self):
        source=(SOURCES/'Components.swift').read_text()
        for forbidden in ['URLSession','StreetClient','NavigationLink','AccountRouter','AsyncImage']:
            self.assertNotIn(forbidden,source)

if __name__=='__main__': unittest.main()
