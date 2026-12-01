"""SVG 専用の検査。アプリの check.sh からは独立して実行する。"""
from collections import Counter
from pathlib import Path
import re
import tempfile
import unittest
import xml.etree.ElementTree as ET
import interface_svg as gen

G = '{http://www.w3.org/2000/svg}g'

class InterfaceSVGTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.out = Path(cls.temp.name)
        cls.model, cls.stats = gen.generate(cls.out)
        cls.docs = {p.name: ET.parse(p) for p in cls.out.glob('*.svg')}

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def test_all_item_keys_exactly_once(self):
        # 仕様のキー列を独立に走査。省略・ワイルドカードは別途具体例でも検査。
        text = (gen.ROOT/'spec/05-screens.md').read_text()
        common = text.split('## 1. 共通の部品')[1].split('## 2.')[0]
        screens = text.split('## 3. 画面の項目表')[1].split('## 4.')[0]
        expected = set()
        for line in (common + screens).splitlines():
            if line.startswith('| `'):
                cols = gen.cells(line)
                tokens = gen.codes(cols[0])
                if tokens[0].startswith('op_') and '.' not in tokens[0]:
                    tokens = [k for k in gen.codes(cols[1]) if k.startswith(tokens[0]+'.') or k.startswith('.')]
                expected.update(k for k in gen.expand(tokens) if '*' not in k and '<' not in k)
        counts = Counter(g.get('id') for d in self.docs.values() for g in d.iter(G))
        for key in expected:
            self.assertEqual(counts[key], 1, key)
        for row in self.model['rows']:
            self.assertEqual(counts[row['key']], 1, row['key'])

    def test_no_unknown_key_ids(self):
        allowed = {r['key'] for r in self.model['rows']} | set(self.model['screens'])
        for doc in self.docs.values():
            for g in doc.iter(G):
                key = g.get('id')
                if not key.startswith(('ref-', 'link-')) and key != 'legend':
                    self.assertIn(key, allowed)

    def test_source_operations_in_contract(self):
        contract_ids = {g.get('id') for g in self.docs['01-contract.svg'].iter(G)}
        for row in self.model['rows']:
            for token in gen.codes(row['source']):
                head = token.split('.')[0]
                names = [head] if head in self.model['operations'] else []
                if head.endswith('*'):
                    names += [n for n in self.model['operations'] if n.startswith(head[:-1])]
                for name in names:
                    self.assertIn('ref-operation-'+name, contract_ids)

    def test_all_contract_operations(self):
        # 見出し形式と表形式の操作を、出力とは独立した正規表現で照合。
        text = (gen.ROOT/'spec/04-contract.md').read_text()
        names = set(re.findall(r'^### `([a-z_]+)`', text, re.M))
        names.update(re.findall(r'^\| `((?:command_|op_)[a-z_]+|sticker_create)`', text, re.M))
        self.assertEqual(names, set(self.model['operations']))
        ids = {g.get('id') for g in self.docs['01-contract.svg'].iter(G)}
        for name in names: self.assertIn('ref-operation-'+name, ids)

    def test_valid_xml_unique_ids_and_editable_text(self):
        for name, doc in self.docs.items():
            ids = [e.get('id') for e in doc.iter() if e.get('id')]
            self.assertEqual(len(ids), len(set(ids)), name)
            self.assertGreater(len(list(doc.iter('{'+gen.NS+'}text'))), 1)
            self.assertFalse(list(doc.iter('{'+gen.NS+'}foreignObject')))

    def test_abbreviations_and_embedded_keys(self):
        keys = {r['key'] for r in self.model['rows']}
        for key in ['review_login.act.password', 'review_login.act.login',
                    'consent.age.act.13_17', 'home.section.joined.st.empty',
                    'setup_icon.act.logout', 'setup_name.act.withdraw',
                    'pin_edit.duration_value', 'pin_edit.capacity_value',
                    'report.act.reason.harassment', 'report.act.reason.other',
                    'profile_edit.st.taken', 'profile_edit.st.upload_failed',
                    'op_invites.list.row.act.disable', 'op_invites.act.reason',
                    'op_sticker.st.verified_locked', 'launch.act.retry',
                    'auth_code.resend_wait', 'map.act.replace_image',
                    'entry.act.review_enter', 'invite.act.issue',
                    'blocks.results.row.act.block']:
            self.assertIn(key, keys)
        self.assertFalse(any('*' in k or '<' in k or k.startswith('txt.') for k in keys))

    def test_no_missing_sources(self):
        for row in self.model['rows']:
            self.assertTrue(row['source'], row['key'])
            if row['original_source']:
                self.assertEqual(row['source'], row['original_source'])
            else:
                self.assertEqual(row['source'], self.model['supplements'][row['key']])
        for doc in self.docs.values():
            self.assertNotIn('（元：未記入）', ''.join(doc.getroot().itertext()))

    def test_supplement_keys_exist(self):
        text = gen.sections((gen.ROOT/'spec/05-screens.md').read_text())[5]
        keys = set(re.findall(r'^\| `([a-z_][a-z_0-9.]*)` \|', text, re.M))
        self.assertEqual(keys, set(self.model['supplements']))
        self.assertFalse(keys - {r['key'] for r in self.model['rows']})

    def test_connection_japanese_coverage(self):
        missing = {}
        for row in self.model['rows']:
            words = set()
            gen.connection(row, self.model, words)
            if words: missing[row['key']] = sorted(words)
        self.assertEqual(missing, {}, '日本語の対応表にない名前: '+str(missing))
        self.assertFalse(set(self.model['operations']) - set(gen.JAPANESE['operations']))
        self.assertEqual(set(gen.CORE), set(gen.JAPANESE['core']))
        # 未知の名前を消したり、日本語扱いしたりしないこと。
        words = set()
        gen.connection(dict(key='sample.value', source='← `unknown_operation.unknown_field`'), self.model, words)
        self.assertEqual(words, {'unknown_operation', 'unknown_field'})

    def test_contract_fields_have_japanese(self):
        missing = {}
        for name, (_, _, fields) in self.model['operations'].items():
            words = set()
            for label in ('入力', '出力'): gen.translate(fields[label], self.model, words)
            if words: missing[name] = sorted(words)
        self.assertEqual(missing, {})

    def test_connection_kinds_and_arrows(self):
        for row in self.model['rows']:
            targets = gen.targets(row, self.model)
            if row['source'] == '画面だけ': self.assertEqual(targets, [])
            for key in re.findall(r'→ 画面 `([^`]+)`', row['source']):
                self.assertIn('画面: '+key, targets)
            if '端末だけ' in row['source']:
                self.assertTrue(any(t.startswith('端末:') or t in gen.CORE for t in targets))
            links = [g for d in self.docs.values() for g in d.iter(G)
                     if g.get('id', '').startswith('link-'+row['key']+'-')]
            self.assertEqual(len(links), len(targets), row['key'])
        row = dict(key='consent.age.act.13_17', source='→ `consent_accept.age_band` = 13_17')
        label = gen.connection(row, self.model)
        for word in ['同意する', '年齢の区分', '13〜17歳', 'にする']: self.assertIn(word, label)
        row['source'] = '← `pin_create` の誤り `daily_limit`'
        self.assertIn('断られたとき', gen.connection(row, self.model))

    def test_core_mapping_symbols_exist(self):
        for name,(file,state,action,ops) in gen.CORE.items():
            code = (gen.ROOT/'app/DigitalExit/Core'/file).read_text()
            for component in name.split(' / '): self.assertIn(component, code)
            for op in ops:
                self.assertTrue(op in self.model['operations'] or op in ['Auth','Realtime','street_api'])
        # コードの直接呼出しを取りこぼさない（間接呼出しは手書き対応表）。
        for name in ['AccountRouter','CommandClient','VisitCoordinator','LocationObserver','ServerClock']:
            file,_,_,ops = gen.CORE[name]
            code=(gen.ROOT/'app/DigitalExit/Core'/file).read_text()
            direct=set(re.findall(r'(?:api\.call|\bcall)\("([a-z_]+)"',code))
            self.assertTrue(direct.issubset(set(ops)), (name,direct-set(ops)))

    def test_generated_files_are_reproducible(self):
        committed=gen.ROOT/'design/interface'
        self.assertEqual(set(self.docs), {p.name for p in committed.glob('*.svg')})
        for name in self.docs:
            self.assertEqual((self.out/name).read_bytes(),(committed/name).read_bytes(),name)

    def test_spec_change_is_reflected(self):
        with tempfile.TemporaryDirectory() as folder:
            root=Path(folder); (root/'spec').mkdir()
            for name in ['04-contract.md','05-screens.md']:
                source=(gen.ROOT/'spec'/name).read_text()
                if name.startswith('05'):
                    source=source.replace('| `home.logo` | ロゴ | |', '| `home.logo` | ロゴ | |\n| `home.new_value` | 新しい値 | `profile_get.name` |')
                (root/'spec'/name).write_text(source)
            model=gen.read_model(root)
            row=next(r for r in model['rows'] if r['key']=='home.new_value')
            self.assertIn('profile_get',gen.targets(row,model))

if __name__ == '__main__':
    unittest.main()
