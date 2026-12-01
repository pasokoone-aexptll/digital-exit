"""仕様の不一致は報告する。生成器の回帰・欠落・誤検出だけを失敗させる。"""
from collections import Counter
from pathlib import Path
import copy
import re
import shutil
import tempfile
import unittest
import interface_map as gen


class InterfaceMapTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.out = Path(cls.temp.name)
        cls.model, cls.stats = gen.generate(cls.out)

    @classmethod
    def tearDownClass(cls): cls.temp.cleanup()

    def row(self, source, key='home.sample'):
        return dict(key=key, source=source, original_source=source, meaning='検査用', section=7)

    def findings(self, source, key='home.sample'):
        model = copy.deepcopy(self.model)
        row = self.row(source,key)
        model['rows'] = [row]; model['edges'] = gen.item_edges(row,model)
        return gen.check(model)

    def test_all_keys_once(self):
        text = (gen.ROOT/'spec/05-screens.md').read_text()
        common=text.split('## 1. 共通の部品')[1].split('## 2.')[0]
        screens=text.split('## 3. 画面の項目表')[1].split('## 4.')[0]
        expected=set()
        for line in (common+screens).splitlines():
            if not line.startswith('| `'): continue
            cols=gen.cells(line); tokens=gen.codes(cols[0])
            if tokens[0].startswith('op_') and '.' not in tokens[0]:
                tokens=[k for k in gen.codes(cols[1]) if k.startswith((tokens[0]+'.','.'))]
            expected.update(k for k in gen.expand(tokens) if '*' not in k and '<' not in k)
        counts=Counter()
        for p in self.out.glob('*.md'):
            if not re.match(r'[12][0-9]-',p.name): continue
            for key in re.findall(r'^  n_[a-f0-9]+\["([a-z_0-9.]+)<br>',p.read_text(),re.M): counts[key]+=1
        for key in expected: self.assertEqual(counts[key],1,key)
        for row in self.model['rows']: self.assertEqual(counts[row['key']],1,row['key'])

    def test_key_expansion(self):
        keys={r['key'] for r in self.model['rows']}
        for key in ['review_login.act.password','consent.age.act.13_17','home.section.joined.st.empty',
                    'setup_icon.act.logout','pin_edit.duration_value','profile_edit.st.upload_failed',
                    'op_invites.list.row.act.disable','op_sticker.st.verified_locked','launch.act.retry']:
            self.assertIn(key,keys)
        self.assertFalse(any('*' in k or '<' in k for k in keys))

    def test_all_contract_operations(self):
        text=(gen.ROOT/'spec/04-contract.md').read_text()
        names=set(re.findall(r'^### `([a-z_]+)`',text,re.M))
        names.update(re.findall(r'^\| `((?:command_|op_)[a-z_]+|sticker_create)`',text,re.M))
        self.assertEqual(names,set(self.model['operations']))
        doc=(self.out/'01-contract.md').read_text()
        for name in names: self.assertIn('("'+name+'　',doc)
        for name in ('person','pin','message','visit'): self.assertIn(name+'（出力の型）',doc)

    def test_A_missing_and_unresolved_are_findings(self):
        self.assertEqual(self.findings('')[0][0],'A')
        self.assertEqual(self.findings('`unknown_field`')[0][0],'A')
        self.assertEqual(self.findings('画面だけ'),[])

    def test_B_input_and_nested_output(self):
        self.assertEqual(self.findings('→ `consent_accept.age_band`'),[])
        self.assertEqual(self.findings('← `presence_get.groups.members.icon_path`'),[])
        self.assertEqual(self.findings('← `pin_list.pins.host.avatar_path`'),[])
        self.assertEqual(self.findings('← `profile_save.avatar_path`'),[])
        self.assertEqual(self.findings('→ `pin_create.place.lat`'),[])
        self.assertIn('B',[f[0] for f in self.findings('→ `pin_create.lat`')])
        for source in ['→ `consent_accept.typo`','← `presence_get.groups.icon_path`',
                       '← `presence_get.groups.members.typo`','← `profile_save.typo`']:
            self.assertIn('B',[f[0] for f in self.findings(source)],source)

    def test_C_errors_and_common_gate(self):
        for word in ('full','unauthorized','membership_required'):
            self.assertEqual(self.findings('← `pin_attend` の誤り `'+word+'`'),[])
        for word in ('name_taken','not_a_word'):
            self.assertIn('C',[f[0] for f in self.findings('← `pin_attend` の誤り `'+word+'`')])
        self.assertIn('C',[f[0] for f in self.findings('← `pin_get` の誤り full')])

    def test_D_account_states(self):
        self.assertIn('D',[f[0] for f in self.findings('→ `pin_create`','setup_name.sample')])
        self.assertEqual(self.findings('→ `profile_save`','setup_name.sample'),[])
        self.assertIn('D',[f[0] for f in self.findings('→ `op_members`')])
        self.assertEqual(self.findings('→ `op_members`','op_home.sample'),[])
        self.assertEqual(self.findings('→ `withdraw_prepare`','blocked_access.sample'),[])
        self.assertIn('D',[f[0] for f in self.findings('→ `consent_accept`','blocked_access.sample')])
        self.assertIn('D',[f[0] for f in self.findings('→ `push_registration.action` = register','blocked_access.sample')])
        self.assertEqual(self.findings('→ `push_registration.action` = remove','blocked_access.sample'),[])
        self.assertEqual(self.model['audiences']['person'],{'active'})
        self.assertEqual(self.model['audiences']['presence_sheet'],{'active'})

    def test_E_unknown_screen(self):
        self.assertEqual(self.findings('→ 画面 `map`'),[])
        self.assertIn('E',[f[0] for f in self.findings('→ 画面 `absent`')])

    def test_F_fabricated_call_and_missing_device(self):
        model=copy.deepcopy(self.model)
        model['calls'].append(('LogoutCoordinator','command_prepare','Commands.swift',1))
        self.assertIn('F',[f[0] for f in gen.check(model)])
        self.assertIn('F',[f[0] for f in self.findings('← 6 §999')])
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            shutil.copytree(gen.ROOT/'app/DigitalExit/Core',root/'app/DigitalExit/Core')
            (root/'app/DigitalExit/Core/Visit/NFCWriter.swift').write_text('')
            self.assertTrue(any(f[0]=='F' and f[1]=='op_sticker.act.write' for f in gen.check(model,root)))

    def test_direct_calls_ignore_comments_and_handle_ternary(self):
        code='// api.call("fake")\n/* call("fake_too") */\nlet x = "call(\\"fake_string\\")"\ntry await call(review ? "checkin_prepare_review" : "checkin_prepare", body)\ntry await api.call("time", payload: [:])'
        self.assertEqual({x for x,_ in gen.direct_calls(code)},{'checkin_prepare_review','checkin_prepare','time'})
        calls=self.model['calls']
        self.assertFalse(any(c=='LogoutCoordinator' for c,_,_,_ in calls))
        self.assertFalse(any(c=='RealtimeClient / SignalState' and op=='account_access' for c,op,_,_ in calls))
        self.assertTrue(any(op=='checkin_prepare_review' for _,op,_,_ in calls))
        self.assertTrue(any(op=='Auth/verify' for _,op,_,_ in calls))

    def test_qualified_value_inside_parentheses_is_read(self):
        edges=gen.item_edges(self.row('→ `report_create.target_id`（`profile_view.person.id`）'),self.model)
        self.assertEqual([(e.direction,e.target,e.path) for e in edges],
                         [('→','report_create','target_id'),('←','profile_view','person.id')])
        self.assertEqual(self.findings('→ `report_create.target_id`（`profile_view.person.id`）'),[])

    def test_section_5_takes_priority_over_original_source(self):
        overridden = []
        for row in self.model['rows']:
            if row['key'] not in self.model['supplements']: continue
            self.assertEqual(row['source'],self.model['supplements'][row['key']],row['key'])
            if row['original_source'] and row['original_source'] != row['source']:
                overridden.append(row['key'])
            for edge in gen.item_edges(row,self.model):
                self.assertIn('・§5',edge.location,row['key'])
        self.assertIn('cmp.presence_group.icons',overridden)
        edges=[e for e in self.model['edges'] if e.key=='cmp.presence_group.icons']
        self.assertEqual([(e.target,e.path) for e in edges],
                         [('presence_get','groups.members.icon_path'),
                          ('presence_get','groups.members.icon_version')])

    def test_original_source_without_section_5_and_screen_only(self):
        unchanged = []
        for row in self.model['rows']:
            if row['key'] in self.model['supplements']: continue
            self.assertEqual(row['source'],row['original_source'],row['key'])
            unchanged.append(row['key'])
        self.assertTrue(unchanged)
        edges=gen.item_edges(self.row('画面だけ'),self.model)
        self.assertEqual([e.category for e in edges],['画面だけ'])

    def test_mermaid_grammar_and_counts(self):
        # 生成器が使用する flowchart の限定した構文を独立に検査する。
        node=re.compile(r'^  (n_[a-f0-9]{16})(?:\[\[|\[|\(|\{\{)"[^"\n]*"(?:\]\]|\]|\)|\}\})$')
        edge=re.compile(r'^  (n_[a-f0-9]{16}) -->\|"[^"\n]*"\| (n_[a-f0-9]{16})$')
        for name,stats in self.stats.items():
            text=(self.out/name).read_text()
            blocks=re.findall(r'```mermaid\n(.*?)\n```',text,re.S)
            self.assertEqual(len(blocks),len(stats))
            for block,(_,count,links) in zip(blocks,stats):
                ids=set(); endpoints=[]; groups=0
                for line in block.splitlines():
                    if line.startswith('flowchart '): self.assertIn(line,('flowchart LR','flowchart TB')); continue
                    if line.startswith('  subgraph '): groups+=1; continue
                    if line=='  end': groups-=1; continue
                    n=node.fullmatch(line); e=edge.fullmatch(line)
                    self.assertTrue(n or e,(name,line))
                    if n:
                        self.assertNotIn(n[1],ids); ids.add(n[1])
                    else: endpoints.append((e[1],e[2]))
                self.assertEqual(groups,0)
                self.assertEqual((len(ids),len(endpoints)),(count,links))
                for a,b in endpoints: self.assertTrue({a,b}<=ids)

    def test_reproducible_files(self):
        names={p.name for p in self.out.glob('*.md')}
        self.assertEqual(names,{p.name for p in (gen.ROOT/'design/interface').glob('*.md')})
        for name in names: self.assertEqual((self.out/name).read_bytes(),(gen.ROOT/'design/interface'/name).read_bytes(),name)

    def test_spec_mutation_changes_output_without_failing(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            (root/'spec').mkdir()
            for name in ('04-contract.md','05-screens.md','06-device.md'):
                source=(gen.ROOT/'spec'/name).read_text()
                if name.startswith('05'):
                    source=source.replace('| `home.logo` | ロゴ | |','| `home.logo` | ロゴ | |\n| `home.new_value` | 新しい値 | ← `presence_get.groups.members.missing` |')
                (root/'spec'/name).write_text(source)
            shutil.copytree(gen.ROOT/'app/DigitalExit/Core',root/'app/DigitalExit/Core')
            model,_=gen.generate(root/'out',root)
            self.assertTrue(any(f[0]=='B' and f[1]=='home.new_value' for f in model['findings']))
            self.assertIn('home.new_value',(root/'out/17-home.md').read_text())

    def test_flow_conditions_and_operator_entry(self):
        doc=(self.out/'00-flow.md').read_text()
        for condition in ('consented=true','missing.first=avatar','前の状態が setup_required','st.offline','settings.act.operator'):
            self.assertIn(condition,doc)
        code=(gen.ROOT/'app/DigitalExit/Core/AccountRouter.swift').read_text()
        # 手書きの条件ラベルが参照する Router の分岐が消えたら見直す。
        for condition in ('next.consented ? .invite_scan : .consent','switch next.missing.first!',
                          'previous == .setup_required','destination != .welcome_done'):
            self.assertIn(condition,code)


if __name__=='__main__': unittest.main()
