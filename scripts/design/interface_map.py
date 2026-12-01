#!/usr/bin/env python3
"""仕様と Core の直接呼び出しから Mermaid と A〜F の照合表を生成する。
実行: python3 -B scripts/design/interface_map.py
旧 interface_svg.py のキー展開・日本語対応表を引き継ぐ。
"""
from pathlib import Path
import re

import argparse

ROOT = Path(__file__).resolve().parents[2]

def codes(s):
    return re.findall(r'`([^`]+)`', s)

def clean(s):
    return s.replace('`', '').replace('**', '').strip()

def cells(line):
    return [v.strip() for v in line.strip().strip('|').split('|')]

def sections(text):
    return {int(m[1]): m[2] for m in re.finditer(r'^## (\d+)\. (.*?)(?=^## |\Z)', text, re.M | re.S)}

def expand(tokens):
    """省略は直前の同種の区切りまで補完する（.row / .act / .st も対応）。"""
    result, base = [], ''
    for token in tokens:
        if token.startswith('.'):
            head = token.split('.')[1]
            parts = base.split('.')
            if head in parts:
                token = '.'.join(parts[:parts.index(head)]) + token
            elif token in ('.duration_value', '.capacity_value'):
                token = base.split('.act.')[0] + token
            elif head in ('act', 'st'):
                token = parts[0] + token
            else:
                token = base.rsplit('.', 1)[0] + token
        elif token.startswith('_'):
            token = base.rsplit('_', 1)[0] + token
        elif '.' not in token and base.startswith('txt.'):
            token = base.rsplit('.', 1)[0] + '.' + token
        else:
            base = token
        result.append(token)
    return result

# 部品の名前・ファイル・日本語説明の索引。操作の辺は core_calls でコードから抽出する。
CORE = {'AuthSession': ('AuthSession.swift',),
 'AccountRouter': ('AccountRouter.swift',),
 'CommandClient': ('Commands.swift',),
 'LogoutCoordinator': ('Commands.swift',),
 'IntentStore': ('IntentStore.swift',),
 'ServerClock': ('ServerClock.swift',),
 'VisitCoordinator': ('Visit/VisitCoordinator.swift',),
 'LocationObserver': ('Location/LocationObserver.swift',),
 'PhoneLocationSource / MapLocator': ('Location/LocationSource.swift',),
 'StreetProjection / StreetArea / PresencePoint': ('Location/LocationGeometry.swift',),
 'PhoneNFCReader': ('Visit/NFCReader.swift',),
 'StickerWriter / PhoneNFCWriter': ('Visit/NFCWriter.swift',),
 'PhonePushDevice / PushCoordinator': ('Push.swift',),
 'RealtimeClient / SignalState': ('Realtime.swift',),
 'HTTPTransport / StreetClient / ConnectionState': ('Transport.swift',)}

# 日本語の対応表。操作・項目・値: spec/04 §0〜14 と spec/02・05。
# 画面と誤りは仕様の表から読み、部品は spec/06 の手順名を使う。
JAPANESE = {
 'operations': dict(line.split('=', 1) for line in """
time=サーバーの時刻を返す
account_access=アカウントの状態を取り直す
policy_get=規約の版と URL を取る
consent_accept=同意する
consent_decline=ログインの情報と保存した同意を消す
invite_accept=招待を確かめる
profile_get=プロフィール
profile_save=名前を直す
profile_avatar_set=プロフィール写真を直す
profile_view=ほかの人のプロフィール
street_icon_get=街のアイコン
street_icon_prepare=画像の送り先
street_icon_publish=画像を公開する
street_get=街の範囲を取る
visit_get=今の滞在を取る
checkin_prepare=入街の試みを受け付ける
checkin_prepare_review=NFC を読んだことにする
checkin_commit=入街を確かめる
checkin_cancel=入街の試みを取り消す
checkin_result=入街の試みの結果を確かめる
visit_observe=位置の観測
visit_end=滞在を終える
presence_mode_set=ゴーストの切り替え
presence_get=気配を取る
pin_list=PIN の一覧
pin_get=PIN を取る
pin_create=PIN を作る
pin_edit=PIN を直す
pin_delete=PIN を消す
pin_attend=PIN に参加する
chat_list=前の投稿を読む
chat_send=チャットの投稿
chat_levels=レベルの出方を今に合わせる
chat_delete=自分の投稿を消す
member_search=名前で探す
notification_list=お知らせの一覧
notification_ack=了解しました
invite_list=招待の履歴
invite_create=招待を出す・再発行する
invite_revoke=招待を消す
block_list=ブロックの一覧
block_set=ブロック・解除
report_create=通報する
withdraw_prepare=退会の確かめ
withdraw_confirm=退会する
push_registration=Push の登録
command_prepare=操作の受付
command_execute=操作を送る
command_status=結果を確かめる
command_cancel=取り消し
op_members=会員の一覧
op_member_suspend=利用停止と解除
op_member_restrict=投稿の制限と解除
op_invite_policy=招待の上限・発行を止める・再開する
op_invites=すべての招待
op_invite_disable=招待を無効にする
op_reports=通報の一覧
op_report_get=通報されたもの
op_report_resolve=対応済み・対応不要
op_message_delete=投稿を消す
op_pin_delete=PIN を消す
op_image_hide=画像の公開を止める
op_filter_words=禁止語の一覧
op_filter_words_set=禁止語を足す・消す
op_policy_raise=規約の版を上げる
op_stickers=ステッカーの一覧
sticker_create=ステッカーの登録
op_sticker_step=照合・設置の確認
op_sticker_move=移設
op_sticker_replace=交換
op_sticker_suspend=停止
op_area_preview=範囲の仮の表示
op_area_publish=範囲の公開
""".strip().splitlines()),
 'fields': dict(line.split('=',1) for line in """
id=ID
ids=公開中にするステッカー
name=名前
age_band=年齢の区分
guardian_declared=保護者の同意
policy_version=同意した版
terms_accepted=規約への同意
expires_at=期限
server_time=サーバーの時刻
status=アカウントの状態
restricted_until=投稿の制限の終わりの時刻
operator=運営の印
review=審査用のアカウント
consented=今の版の規約に同意済みか
hidden_images=運営が公開を止めた画像
missing=足りないもの
version=版
terms_url=規約の URL
privacy_url=プライバシーの URL
accepted=受け付けた
code=招待QR の中身
avatar_path=プロフィール写真の場所
avatar_version=プロフィール写真の版
avatar_upload_path=次に送る画像の場所
path=送った場所
person=人の見え方
blocked_by_me=自分がブロックした人
contribution_path=自分が出した画像の場所
contribution_version=自分が出した画像の版
today_path=今日の自分の街のアイコンの場所
today_version=今日の自分の街のアイコンの版
next_shuffle_at=次の割り当ての時刻
upload_path=画像の送り先
area=街の範囲
area_version=範囲の版
stickers=ステッカー
my_visit_count=入街の回数
visit_count=入街の回数
visit=滞在
ghost_preference=ゴーストの選び
mode_version=モードの版
street_id=街の ID
state=状態
is_writer=更新する端末か
last_seq=最後の番号
ghost=ゴースト
level=レベル
entered_at=入った時刻
sticker_id=ステッカーの ID
attempt_id=試みの ID
accept_until=受付の期限
sticker_name=ステッカーの名前
entered=新しく入ったか
canceled=取り消し済み
visit_id=滞在の ID
seq=番号
observed_at=観測の時刻
accuracy_m=精度
verdict=判定
point=気配の点
result=結果
reason=理由
request_id=要求の ID
count=街の人数
groups=気配のまとまり
center=中心
lat=緯度
lon=経度
x=平面の座標
y=平面の座標
members=人
icon_id=画像の ID
icon_path=街のアイコンの画像の場所
icon_version=街のアイコンの画像の版
pin=PIN
pins=PIN の一覧
host=ホスト
body=本文
place=場所
recruiting=募集モード
capacity=定員
counts=人数
arrived=現地
planned=参加予定
my_state=参加の状態
created_at=作った時刻
duration_min=表示時間を分で
action=操作
message=投稿
messages=投稿の一覧
kind=種類
author=書いた人
level_since=その滞在に入った時刻
mentions=メンション
name_at_send=投稿のときの名前
mine=自分の投稿
before=前の投稿
after=続き
has_more=続き
levels=レベル
author_ids=投稿の書いた人
query=探す名前
people=人の見え方
for=どの画面から呼んだか
items=お知らせの一覧
pin_id=PIN の ID
pin_body=今の PIN の本文
actor=参加した人・メンションした人
message_id=元の投稿の ID
acked=了解しました
current=使える招待のうち最後に出したもの
remaining=残りの数
weekly_limit=招待の1週間の数
paused=招待の発行を止めている
history=招待の履歴
recipient=使った人
revoked=消された
blocked=ブロック
target_kind=対象の種類
target_id=対象の ID
description=説明
ticket=退会の確かめ
environment=環境
token=コード・トークン
registered=登録
completed=完了済み
expired=期限切れ
updated=変わった
deleted=消した
withdrawn=退会
suspended=停止
until=終わりの時刻
invite_paused=招待の発行を止めている
invites=招待
issuer=出した人
reports=通報
reporter=通報した人
target_person=通報された人
evidence=投稿の本文・PIN の本文と場所・画像の場所と版
resolution=対応済み・対応不要
resolved=対応した
report_id=通報の ID
hidden=公開から外す
words=禁止語
add=足す
remove=消す
step=段
updated_at=変えた時刻
""".strip().splitlines()),
 'values': dict(line.split('=',1) for line in """
13_17=13〜17歳
18_plus=18歳以上
true=真
false=偽
null=なし
none=参加していない
join=参加する
cancel=参加を取り消す
arrive=現地につきました
leave=参加をやめる
avatar=プロフィール写真
street_icon=街のアイコン
spam=スパム
harassment=嫌がらせ
other=その他
otp=コードを送る
verify=コードで入る
password=審査用のアカウントで入る
user=メールアドレスの変更
email=メールアドレス
email_change=メールアドレスの変更
logout=ログアウト
toast=地図の上の帯
Auth=ログイン・メール
Storage=画像
Realtime=変わったことの合図
street_api=操作の入口
Home=Home
PIN=PIN
ID=ID
NFC=NFC
URL=URL
""".strip().splitlines()),
 # spec/04 の状態・選択肢と spec/05 の参照表記。
 'terms': dict(line.split('=',1) for line in """
QR=招待QR
UUID=ID の文字列
block=ブロック
icon=街のアイコン
icon_=街のアイコン
mention=メンション
report=通報の sheet
withdraw=退会の確かめ
op_area_=範囲の仮の表示・公開
op_member_=利用停止・投稿の制限
op_report_=通報されたもの・対応
op_sticker_=照合・設置・移設・交換・停止
closed=片付いた
open=片付いていない
development=開発
production=本番
ended=滞在が終わった
handled=対応済み
no_action=対応不要
ignored=番号が古い・重なった
inside=中
outside=外
installed=設置済み
manual=スイッチを切ったとき
pending=受付中
published=公開中
register=登録
replaced=交換済み
sheet=画面
succeeded=成功
verified_locked=照合済み
""".strip().splitlines()),
 'core': dict(zip(CORE, [
 'ログインの情報・コードを送る・確かめる', 'アカウントの状態を取り直す',
 '送り途中の操作の受付・結果を確かめる', 'ログアウト', '意思の記録',
 '時計を合わせる', '入街・ゴースト・退出・再開', '位置の観測',
 '位置の取得・現在地に戻る', '位置を平面の座標に変える・中か外かを決める・気配の点を決める',
 'NFC を読む（入街）', 'NFC を書く・照合する・ロックする（運営）',
 'Push の許可・登録・通知', '変わったことの合図', 'サーバーとの通信・通信できないとき'])),
}


def japanese(model):
    return {**JAPANESE['fields'], **JAPANESE['values'], **model['errors_ja'],
            **JAPANESE['terms'], **JAPANESE['operations'], **JAPANESE['core']}

TOKEN = re.compile(r'[A-Za-z_][A-Za-z_0-9]*|13_17|18_plus')

def translate(text, model, missing=None):
    names = japanese(model)
    def replace(match):
        word = match[0]
        if word not in names:
            if missing is not None: missing.add(word)
            return word
        return names[word] + '（' + word + '）'
    # 文書の依頼番号は名前ではない。識別子の各段は「の」で読む。
    text = re.sub(r'（[^（）]*P-\d+[a-z]?[^（）]*）', '', text)
    text = re.sub(r'(?<=[a-z_])\.(?=[a-z_])', ' の ', text)
    return TOKEN.sub(replace, clean(text))


def read_model(root=ROOT):
    screen_text = (root/'spec/05-screens.md').read_text()
    contract_text = (root/'spec/04-contract.md').read_text()
    ss, cs = sections(screen_text), sections(contract_text)
    operations = {}
    error_words = set(re.findall(r'^\| `([a-z_]+)` \| \d+', cs[0], re.M))
    for section, body in cs.items():
        if section not in range(2, 11) and section != 12:
            continue
        for m in re.finditer(r'^### `([a-z_]+)`([^\n]*)\n(.*?)(?=^### |\Z)', body, re.M | re.S):
            name, suffix, detail = m.groups()
            fields = {}
            for label in ('呼べる人', '入力', '出力'):
                found = re.search(label + r'：(.*?)(?=。|\n|$)', detail)
                fields[label] = clean(found[1]) if found else '記載なし'
            fields['誤り'] = '、'.join(sorted(error_words.intersection(codes(detail)))) or '共通の門のみ'
            operations[name] = (section, '受付' in suffix, fields)
    for section, table in [(0, cs[0].split('### 0-6.')[1]), (14, cs[14])]:
        for line in table.splitlines():
            if not line.startswith('| `'): continue
            row = cells(line)
            name = codes(row[0])[0]
            operations[name] = (section, '受付' in row[0], {'呼べる人': '利用中' if section == 0 else '運営', '入力': clean(row[1]), '出力': clean(row[2]), '誤り': clean(row[3]) if len(row)>3 else '、'.join(sorted(error_words.intersection(codes(line)))) or '共通の門のみ'})
    rows, titles = [], {0: '共通の部品'}
    screen_names = [codes(cells(l)[0])[0] for l in ss[2].splitlines() if l.startswith('| `')]
    screen_names.remove('op_*')
    # 状態の集合は契約の op_stickers の出力から読む。
    sticker_states = re.findall(r'`([a-z_]+)`（', next(l for l in cs[14].splitlines() if l.startswith('| `op_stickers`')))
    def concrete(k):
        if 'setup_*' in k:
            return [k.replace('setup_*', s) for s in screen_names if s.startswith('setup_')]
        if 'home.section.*' in k:
            headings = next(l for l in ss[3].splitlines() if l.startswith('| `home.section.mine`'))
            return [k.replace('home.section.*', h) for h in expand(codes(cells(headings)[0]))]
        if '<ステッカーの状態>' in k:
            return [k.replace('<ステッカーの状態>', s) for s in sticker_states]
        if '*' in k: raise ValueError('未対応のキー: ' + k)
        return [k]
    def add(keys, meaning, source, section):
        tokens = codes(meaning)
        if tokens and tokens[0].startswith('txt.'):
            for old, new in zip(tokens, expand(tokens)):
                if old.startswith(('txt.','.')) or ('.' not in old and old not in screen_names and old not in operations and not old.startswith('op_')):
                    meaning = meaning.replace('`'+old+'`', '`'+new+'`')
        parts = meaning.split(' / ')
        for i, k in enumerate(keys):
            item_meaning = parts[i] if len(parts) == len(keys) else meaning
            for key in concrete(k):
                rows.append(dict(key=key, meaning=item_meaning, source=source, section=section))
    for number, text in [(0, ss[1]), (3, ss[3])]:
        section = 0
        for line in text.splitlines():
            m = re.match(r'### 3-(\d+)\. (.*)', line)
            if m: section = int(m[1]); titles[section] = clean(m[2]); continue
            if line.startswith('| `'):
                row = cells(line)
                if section == 12:
                    screen = codes(row[0])[0]
                    screen_names.append(screen)
                    keys = [k for k in expand([t for t in codes(row[1]) if t.startswith(screen + '.') or t.startswith('.')]) if k.startswith(screen + '.')]
                    add(keys, row[1], row[2], section)
                else:
                    keys = expand(codes(row[0]))
                    add(keys, row[1], row[2], section)
                    # 中身列で定義されている追加の項目。別画面・cmp・txt の参照は除く。
                    owner = keys[0].split('.')[0]
                    embedded = [k for k in codes(row[1]) if k.startswith(owner+'.') and k not in keys and '*' not in k]
                    add(embedded, row[1], row[2], section)
            elif line.startswith('**`profile_edit`**'):
                add([k for k in expand([k for k in codes(line)[1:] if not k.startswith('txt.')]) if k.startswith('profile_edit.')], line.split('：',1)[1], '', section)
    # 同じ項目への言及は定義を優先し、箱は一つだけ。
    unique = {}
    for row in rows:
        unique.setdefault(row['key'], row)
    labels = {}
    for line in ss[4].splitlines():
        if line.startswith('| `txt.'):
            row = cells(line)
            keys = expand(codes(row[0]))
            values = row[1].split(' / ')
            for i,key in enumerate(keys): labels[key] = clean(values[i] if len(values)==len(keys) else row[1])
    supplements = {codes(cells(l)[0])[0]: cells(l)[1] for l in ss[5].splitlines()
                   if l.startswith('| `') and re.fullmatch(r'[a-z_][a-z_0-9.]*', codes(cells(l)[0])[0])}
    for key, row in unique.items():
        row['original_source'] = row['source']
        row['source'] = supplements.get(key, row['source'])
    screen_ja = {codes(cells(l)[0])[0]: clean(cells(l)[1]) for l in ss[2].splitlines() if l.startswith('| `')}
    for name in screen_names:
        if name.startswith('op_'): screen_ja[name] = screen_ja['op_*']
    screen_ja['cmp'] = '共通の部品'
    errors_ja = {codes(cells(l)[0])[0]: clean(cells(l)[2]) for l in cs[0].splitlines()
                 if re.match(r'^\| `[a-z_]+` \| \d+', l)}
    flows = [(codes(cells(l)[0])[0], clean(cells(l)[2])) for l in ss[2].splitlines() if l.startswith('| `')]
    return dict(supplements=supplements, screen_ja=screen_ja, errors_ja=errors_ja, rows=list(unique.values()), titles=titles, screens=screen_names, operations=operations, labels=labels, flows=flows, cs=cs, errors=error_words, states=re.findall(r'^\| `(st\.[a-z_]+)` \| (.*?) \|',ss[0],re.M))


from dataclasses import dataclass
from collections import Counter
import hashlib


def kind(key):
    return 'action' if '.act.' in key and '.st.' not in key else 'value'


def without_notes(text):
    """日本語の括弧は入れ子ごと除く。型の波括弧は保持する。"""
    depth, result = 0, []
    for c in text:
        if c == '（': depth += 1
        elif c == '）': depth = max(0, depth - 1)
        elif not depth: result.append(c)
    return ''.join(result)


def shape(text, aliases=None):
    """仕様の擬似 JSON を木にする。配列は要素の木、別名は参照先の木。"""
    aliases = aliases or {}
    tokens = re.findall(r'[a-z_][a-z_0-9]*|[{}\[\]:,]', without_notes(clean(text)))
    def value(i):
        if i >= len(tokens): return {}, i
        t = tokens[i]
        if t == '[':
            result, i = value(i+1)
            while i < len(tokens) and tokens[i] != ']': i += 1
            return result, i+1
        if t != '{': return aliases.get(t, {}), i+1
        result = {}; i += 1
        while i < len(tokens) and tokens[i] != '}':
            key = tokens[i]; i += 1
            if not re.fullmatch('[a-z_][a-z_0-9]*', key): continue
            child = aliases.get(key, {})
            if i < len(tokens) and tokens[i] == ':': child, i = value(i+1)
            result[key] = child
        return result, i+1
    if not tokens: return {}
    return value(0)[0]


def operation_details(m):
    details = {}
    for body in m['cs'].values():
        for match in re.finditer(r'^### `([a-z_]+)`[^\n]*\n(.*?)(?=^### |\Z)', body, re.M | re.S):
            details[match[1]] = match[2]
    for name, (section, command, fields) in m['operations'].items():
        if name in details:
            # 句点は括弧内にもあるため、行と次のフィールドで区切る。
            for label in ('呼べる人', '入力', '出力'):
                match = re.search(label+r'：(.*?)(?=。(?:入力|出力|制限|誤り)|\n|$)', details[name])
                if match: fields[label] = clean(match[1]).rstrip('。')
        else:
            details[name] = '\n'.join(l for l in m['cs'][section].splitlines() if '`'+name+'`' in l)
        errors = m['errors'].intersection(codes(details[name]))
        fields['誤り'] = '、'.join(sorted(errors)) or '共通の門のみ'
    return details


def schemas(m, details):
    aliases = {}
    person = next(l for l in m['cs'][0].splitlines() if '人の見え方（' in l)
    aliases['person'] = shape(next(c for c in codes(person) if c.startswith('{')))
    for name, sec, title in [('pin',6,'PIN の形'), ('message',7,'投稿の形')]:
        block = m['cs'][sec].split('### '+title)[1].split('### ')[0]
        aliases[name] = shape(next(c for c in codes(block) if c.startswith('{')), aliases)
    outputs = dict(aliases)
    for _ in range(len(m['operations'])):
        for name, (_, _, fields) in m['operations'].items():
            raw = fields['出力']
            if 'と同じ' in raw:
                match = re.search(r'\b[a-z_]+\b', raw)
                outputs[name] = outputs.get(match[0], {}) if match else {}
            else: outputs[name] = shape(raw, {**outputs, **aliases})
    # 文章で定義された型の継続。値は仕様の該当箇所から抽出する。
    visit = re.search(r'\n\s*`(\{id, street_id,.*?\})`', details['visit_get'])
    aliases['visit'] = shape(visit[1]) if visit else {}
    for name in outputs:
        if 'visit' in outputs[name]: outputs[name]['visit'] = aliases['visit']
    if 'missing' in details['account_access']: outputs['account_access']['missing'] = {}
    for name in ('op_sticker_step','op_sticker_move','op_sticker_suspend'):
        if '1行' in m['operations'][name][2]['出力']:
            outputs[name] = outputs['op_stickers'].get('stickers', {}).copy()
    if '上の1行' in m['operations']['op_report_get'][2]['出力']:
        outputs['op_report_get'] = {**outputs['op_reports']['reports'], 'evidence': {}}
    inputs = {}
    for name, (_, _, fields) in m['operations'].items():
        # 入力欄のコード片。選択肢を項目と混同しないよう括弧注記を除く。
        raw = without_notes(fields['入力']).split('。')[0]
        if raw.startswith('{}'):
            inputs[name] = {}
            for part in re.findall(r'\{[^{}]*\}',raw): inputs[name].update(shape(part))
        else:
            inputs[name] = shape('{'+raw.replace('、',',')+'}')
        if name == 'pin_edit':
            match = re.search(r'変える項目（(.*?)）', details[name])
            if match: inputs[name].update({k: {} for k in codes(match[1])})
        for extra in re.findall(r'- 入力 `([a-z_]+)`', details[name]): inputs[name][extra] = {}
    return inputs, outputs


@dataclass(frozen=True)
class Edge:
    key: str
    direction: str
    target: str
    category: str
    path: str = ''
    error: str = ''
    label: str = ''
    location: str = ''


def item_edges(row, m):
    source = row['source']; result = []
    loc = 'spec/05 §1' if row['section'] == 0 else 'spec/05 §3-'+str(row['section'])
    if row['key'] in m['supplements']: loc += '・§5'
    if source == '画面だけ': return [Edge(row['key'], '←', '画面だけ', '画面だけ', location=loc)]
    default = '→' if kind(row['key']) == 'action' else '←'
    direction = default
    # 明示の矢印で区切り、同じ節内の各参照に同じ向きを保つ。
    chunks = re.split(r'([→←])', source)
    for chunk in chunks:
        if chunk in ('→','←'): direction = chunk; continue
        if not chunk.strip(): continue
        label = translate(chunk.strip(' 、'), m)
        def add(target, category, path='', error=''):
            result.append(Edge(row['key'], direction, target, category, path, error, label, loc))
        screen = re.search(r'画面 `([^`]+)`', chunk)
        if screen: add(screen[1], '画面'); continue
        if '端末だけ' in chunk: add(clean(chunk), '端末だけ')
        if 'Auth' in chunk: add('Auth', '操作'); continue
        if 'Storage' in chunk: add('Storage', '操作')
        refs = re.findall(r'6\s*§(\d+(?:-\d+)?)', chunk)
        if '6 の状態の名前' in chunk or chunk.strip() == '6': refs.append('状態の名前')
        for ref in refs: add('6 §'+ref, '部品')
        for ref in re.findall(r'3 の [\d-]+', chunk): add(ref, '数の決まり')
        error_match = re.search(r'の誤り\s+`?([a-z_]+)`?', chunk)
        error = error_match[1] if error_match else ''
        for ref in re.findall(r'(?:4 の 0-2|2\. 要件 [\d-]+|00-tech-baseline(?:\.md)?|地図の toast（5 §4-5）)', chunk):
            add(ref, '数の決まり' if ref != '地図の toast（5 §4-5）' else '数の決まり')
        for token_match in re.finditer(r'`([^`]+)`', chunk):
            token = token_match[1]
            if token == error: continue
            head, _, path = token.partition('.')
            if head in m['operations']:
                saved = direction
                # 括弧内の qualified path は入力に渡す値の出所。
                prefix = chunk[:token_match.start()]
                if path and prefix.count('（') > prefix.count('）'):
                    direction = '←'
                elif path and '→' not in source and '←' not in source:
                    # 元の列の操作.項目は入力欄でなければ出力を読む。
                    if path.split('.')[0] in m.get('outputs',{}).get(head,{}) and path.split('.')[0] not in m.get('inputs',{}).get(head,{}): direction = '←'
                add(head, '操作', path, error)
                direction = saved
            elif head.endswith('*'):
                for op in m['operations']:
                    if op.startswith(head[:-1]): add(op, '操作', path, error)
            elif head in ('pin','person','message'): add(head, '型', path)
            elif head in m['screens']: add(head, '画面')
        # 元の表の省略表記は推測で操作に割り振らず未解決として保存。
        if not any(e.label == label for e in result): add(clean(chunk), '未解決')
    meaning = row['meaning']
    if row['section'] == 12:
        owner = row['key'].split('.')[0]
        matches = [x for x in re.finditer(r'`([^`]+)`',meaning) if x[1].startswith((owner+'.','.'))]
        expanded = expand([x[1] for x in matches])
        for i,key in enumerate(expanded):
            if key == row['key']:
                meaning = meaning[matches[i].end():matches[i+1].start() if i+1<len(matches) else len(meaning)]
                break
        else: meaning = ''
    for destination in re.findall(r'→\s*`([a-z_]+)`', meaning):
        if not any(e.category=='画面' and e.target==destination for e in result):
            result.append(Edge(row['key'],'→',destination,'画面',label='押すと '+m['screen_ja'].get(destination,destination),location=loc))
    for ref in re.findall(r'6\s*§(\d+(?:-\d+)?)',meaning):
        if not any(e.target=='6 §'+ref for e in result):
            result.append(Edge(row['key'],default,'6 §'+ref,'部品',label='端末の手順（中身の列）',location=loc))
    return list(dict.fromkeys(result))


def strip_swift_comments(code):
    # 文字列を保持し、コメントの中の call を検出しない。
    return re.sub(r'"(?:\\.|[^"\\])*"|//[^\n]*|/\*.*?\*/',
                  lambda x: ' ' if x[0].startswith(('//','/*')) else x[0], code, flags=re.S)


def direct_calls(code):
    code = strip_swift_comments(code)
    calls = []
    pattern = r'\b(?:call|request|signIn)\s*\(\s*(?:path:\s*)?((?:"[^"\n]+"|[a-zA-Z_]+\s*\?\s*"[^"\n]+"\s*:\s*"[^"\n]+"))'
    for match in re.finditer(pattern, code):
        for name in re.findall(r'"([^"\n]+)"', match[1]):
            if name.startswith('auth/v1/'): name = 'Auth/'+name.removeprefix('auth/v1/')
            elif name == 'rest/v1/rpc/street_api': name = 'street_api'
            calls.append((name, code[:match.start()].count('\n')+1))
    if re.search(r'\bsend\(connection, topic, "phx_join"', code):
        calls.append(('Realtime', code[:code.index('"phx_join"')].count('\n')+1))
    return calls


def core_calls(root):
    """同一ファイルの別部品の呼出しを流用しない。Commands は宣言で分ける。"""
    result = []
    for component, (file,) in CORE.items():
        path = root/'app/DigitalExit/Core'/file
        code = path.read_text() if path.exists() else ''
        offset = 0
        if file == 'Commands.swift':
            split = code.find('@MainActor final class LogoutCoordinator')
            if component == 'CommandClient': code = code[:split]
            else: offset = code[:split].count('\n'); code = code[split:]
        for operation, line in direct_calls(code):
            result.append((component, operation, file, line+offset))
    return list(dict.fromkeys(result))


DEVICE_COMPONENTS = {
    '1': ('LogoutCoordinator', 'logout'), '2': ('ServerClock','synchronize'),
    '3': ('IntentStore','read'), '4': ('VisitCoordinator','enter'),
    '5': ('LocationObserver','receive'), '6': ('VisitCoordinator','selectGhost'),
    '7': ('VisitCoordinator','resume'), '7-2': ('AccountRouter','refresh'),
    '8': ('PhoneLocationSource / MapLocator','locate'), '9': ('PhoneNFCReader','read'),
    '9-1': ('PhoneNFCReader','read'), '9-2': ('StickerWriter / PhoneNFCWriter','write'),
    '10': ('PhonePushDevice / PushCoordinator','foreground'),
    '11': ('RealtimeClient / SignalState','receive'),
    '12': ('HTTPTransport / StreetClient / ConnectionState','call'),
    '状態の名前': ('LocationObserver','state'),
}


def audiences(m, root):
    """Router の case→move と §2 の入口から状態集合を伝播する。"""
    code = (root/'app/DigitalExit/Core/AccountRouter.swift').read_text()
    result = {s: set() for s in m['screens']}
    result['welcome'] = {'signed_out'}
    result['launch'] = {'unregistered','consent_required','setup_required','active','suspended','withdrawn'}
    block = code.split('switch next.status {',1)[1].split('} catch',1)[0]
    for match in re.finditer(r'^            case (.*?):(.*?)(?=^            case |\Z)', block, re.M|re.S):
        states = set(re.findall(r'\.([a-z_]+)', match[1]))
        for dest in re.findall(r'move\(\.([a-z_]+)\)', match[2]): result.setdefault(dest,set()).update(states)
        if 'next.consented ? .invite_scan : .consent' in match[2]:
            result['invite_scan'].update(states); result['consent'].update(states)
        if 'showWelcome(' in match[2]: result['welcome_done'].update(states)
    for screen in ('home','map','inbox','settings'): result[screen] = {'active'}
    for screen in result:
        if screen.startswith('op_'): result[screen] = {'operator'}
    # 入口に書かれたキーの所有画面。遷移後の再振り分け先は Router を優先。
    fixed = {s for s,v in result.items() if v}
    flows = [(s, re.findall(r'\b[a-z_][a-z_0-9.]*\b', origin)) for s,origin in m['flows']]
    for e in m['edges']:
        if e.category == '画面': flows.append((e.target, [e.key]))
    result['cmp'] = {'active'}
    for _ in result:
        for dest, origins in flows:
            if dest in fixed or dest not in result: continue
            for origin in origins: result[dest].update(result.get(origin.split('.')[0],set()))
    # 共通部品は利用中の表示。未認証でも使う dialog は操作を持たない。
    result['cmp'] = {'active'}
    return result


def allowed_states(name, fields, label=""):
    who = fields['呼べる人']
    all_login = {'unregistered','consent_required','setup_required','active','suspended','withdrawn','operator'}
    if name == 'withdraw_confirm': return all_login
    if name == 'push_registration':
        return all_login if re.search(r'\bremove\b',label) else {'active','operator'}
    if '運営' in who: return {'operator'}
    if '初期設定' in who: return {'setup_required','active','operator'}
    if '滞在の後始末' in who: return {'consent_required','setup_required','active','operator'}
    if 'ログイン' in who:
        if name == 'consent_decline': return {'unregistered'}
        if name in ('consent_accept','invite_accept'): return all_login-{'suspended','withdrawn'}
        return all_login
    return {'active','operator'}


def check(m, root=ROOT):
    findings = []
    def issue(test, key, target, why, loc):
        value = (test,key,target,why,loc)
        if value not in findings: findings.append(value)
    for row in m['rows']:
        edges = [e for e in m['edges'] if e.key == row['key']]
        if not edges: issue('A',row['key'],'なし','元・§5 に接続先がない','spec/05 §1・§3・§5')
        for e in edges:
            loc = e.location
            if e.category == '未解決':
                issue('A',e.key,e.target,'省略・文章のみの参照で接続先を一意に特定できない',loc)
            if e.category == '画面' and e.target not in m['screens']:
                issue('E',e.key,e.target,'画面キーが §2・§3-12 にない',loc)
            if e.target in m['operations']:
                section, _, fields = m['operations'][e.target]; loc += ' / spec/04 §'+str(section)
                if e.path:
                    tree = m['inputs' if e.direction == '→' else 'outputs'][e.target]
                    for part in e.path.split('.'):
                        if part not in tree:
                            issue('B',e.key,e.target+'.'+e.path,('入力' if e.direction=='→' else '出力')+'に段「'+part+'」がない',loc); break
                        tree = tree[part]
                if e.error:
                    gate = set(re.findall(r'`([a-z_]+)`',m['cs'][0].split('### 0-4.')[1].split('### 0-5.')[0])) & m['errors']
                    if e.error not in set(re.findall('[a-z_]+',fields['誤り'])) | gate:
                        issue('C',e.key,e.target+' / '+e.error,'その操作と共通の門に誤りの語がない',loc+'・§0-4')
                states = m['audiences'].get(e.key.split('.')[0],set())
                # §3-3 の中身列が分ける未登録／同意待ちの二つの操作。
                if e.target == 'consent_decline' and row['meaning'].startswith('未登録：') and row['source'].startswith('`consent_decline` /'):
                    states = states & {'unregistered'}
                bad = states - allowed_states(e.target,fields,e.label)
                if not states or bad:
                    issue('D',e.key,e.target,'画面の状態を特定できない' if not states else '画面の状態 '+','.join(sorted(bad))+' は呼べる人「'+fields['呼べる人']+'」に含まれない',loc+' / spec/05 §2 / AccountRouter')
            if e.category == '部品':
                ref = e.target.removeprefix('6 §'); mapping = DEVICE_COMPONENTS.get(ref, DEVICE_COMPONENTS.get(ref.split('-')[0]))
                if not mapping:
                    issue('F',e.key,e.target,'手順を行う Core の部品を特定できない',loc+' / spec/06'); continue
                component, symbol = mapping
                path = root/'app/DigitalExit/Core'/CORE[component][0]
                code = strip_swift_comments(path.read_text()) if path.exists() else ''
                if not re.search(r'\b(?:func|var|let)\s+'+symbol+r'\b',code):
                    issue('F',e.key,e.target,'手順の実装 '+component+'.'+symbol+' がない',loc+' / spec/06')
    for component, operation, file, line in m['calls']:
        actual = core_calls(root)
        if (component,operation,file,line) not in actual:
            issue('F',component,operation,'直接呼び出しがコードにない','Core/'+file+':'+str(line))
    return findings


LEGEND = '凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。\n\n自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。\n'


def escape(text):
    return clean(text).replace('&','&amp;').replace('"','&quot;').replace('<','&lt;').replace('>','&gt;').replace('|','&#124;').replace('\n','<br>')


class Diagram:
    def __init__(self, title, direction='LR'):
        self.title = title; self.lines = ['flowchart '+direction]; self.nodes = {}; self.links = []
    def node(self, key, label, category='項目'):
        ident = 'n_'+hashlib.sha256(key.encode()).hexdigest()[:16]
        if ident not in self.nodes:
            self.nodes[ident] = key
            left,right = {'操作':('(',')'),'型':('(',')'),'部品':('[[',']]'),'画面':('{{','}}')}.get(category,('[',']'))
            self.lines.append(f'  {ident}{left}"{escape(label)}"{right}')
        return ident
    def edge(self, a, b, label):
        self.links.append((a,b,label)); self.lines.append(f'  {a} -->|"{escape(label)}"| {b}')
    def markdown(self):
        assert len(self.nodes) == len(set(self.nodes.values()))
        assert all(a in self.nodes and b in self.nodes for a,b,_ in self.links)
        return '## '+self.title+'\n\n```mermaid\n'+'\n'.join(self.lines)+'\n```\n'


def target_label(e,m):
    if e.category == '画面': return e.target+'\n'+m['screen_ja'].get(e.target,'未定義の画面')
    if e.category == '部品':
        ref = e.target.removeprefix('6 §'); mapping = DEVICE_COMPONENTS.get(ref, DEVICE_COMPONENTS.get(ref.split('-')[0]))
        return e.target+'\n'+m['device_titles'].get(ref,'状態の名前')+('\n'+mapping[0] if mapping else '')
    return e.target+'\n'+japanese(m).get(e.target,e.category)


def diagrams(m):
    docs = {}
    for section,title in m['titles'].items():
        rows = [r for r in m['rows'] if r['section']==section]
        ds = []
        for screen in dict.fromkeys(r['key'].split('.')[0] for r in rows):
            d = Diagram(screen+'　'+m['screen_ja'].get(screen,screen)); ds.append(d)
            d.lines.append('  subgraph screen_'+screen+'["'+escape(screen+'　'+m['screen_ja'].get(screen,screen))+'"]')
            ids = {}
            for row in rows:
                if row['key'].split('.')[0] != screen: continue
                meaning = re.sub(r'`(txt\.[a-z0-9_.*]+)`',lambda q:m['labels'].get(q[1],q[1]),row['meaning'])
                if row['key'].startswith('consent.age.act.'):
                    meaning = m['labels'].get('txt.consent.age_'+row['key'].rsplit('.',1)[1],meaning)
                if not meaning:
                    meaning = {'uploading':'送っている間','failed':'失敗した','saved':'保存した','taken':'名前が使われている','invalid':'入力が正しくない','upload_failed':'画像を送れなかった'}.get(row['key'].rsplit('.',1)[-1], '項目の中身は記載なし')
                ids[row['key']] = d.node(row['key'],row['key']+'\n'+meaning)
            d.lines.append('  end')
            for e in m['edges']:
                if e.key not in ids or e.category=='画面だけ': continue
                b = d.node('target:'+e.category+':'+e.target,target_label(e,m),e.category)
                a = ids[e.key]
                d.edge(a,b,e.label) if e.direction=='→' else d.edge(b,a,e.label)
        name = '10-common.md' if section==0 else f'{10+section:02d}-{rows[0]["key"].split(".")[0]}.md'
        docs[name] = ds
    # §3-8 は項目表を持たず共通 dialog を使う画面。
    d = Diagram('exit_dialog　'+m['screen_ja']['exit_dialog'])
    d.lines.append('  subgraph screen_exit_dialog["exit_dialog　退出の確認"]')
    d.node('reference:cmp.confirm_dialog','cmp.confirm_dialog\n退出の題・説明・はい・いいえ（spec/05 §3-8）','部品')
    d.lines.append('  end')
    docs['18-map.md'].append(d)
    contracts = []
    for sec in sorted({v[0] for v in m['operations'].values()}):
        d = Diagram('spec/04 §'+str(sec)+'　'+clean(m['cs'][sec].splitlines()[0]),'TB'); contracts.append(d)
        for name,(section,command,fields) in m['operations'].items():
            if section!=sec: continue
            display = dict(fields)
            if name in ('account_access','member_search'):
                for line in m['details'][name].splitlines():
                    if ('のとき `missing`' in line or line.startswith('- 入力 `')): display['追加の項目'] = clean(line.lstrip(' -'))
            d.node(name,name+'　'+JAPANESE['operations'].get(name,name)+('（受付）' if command else '')+'\n'+'\n'.join(k+'：'+translate(v,m) for k,v in display.items()),'操作')
    for name,sec in [('person',0),('pin',6),('message',7),('visit',4)]:
        d = next(d for d in contracts if d.title.startswith('spec/04 §'+str(sec)+'　'))
        def describe(tree):
            return '{'+', '.join(k+(': '+describe(v) if v else '') for k,v in tree.items())+'}'
        tree = m['outputs'].get(name, m['outputs']['visit_get'].get('visit',{}))
        d.node('type:'+name,name+'（出力の型）\n'+translate(describe(tree),m),'型')
    for sec,name in [(1,'Auth'),(11,'Storage'),(13,'Realtime')]:
        d = Diagram('spec/04 §'+str(sec)+'　'+name,'TB'); contracts.append(d)
        body = m['cs'][sec].split('Auth の設定')[0]
        for i,line in enumerate(body.splitlines()[1:]):
            if not line.strip() or line.startswith('| ---') or line=='---': continue
            d.node(name+str(i),translate(line,m),'操作')
    docs['01-contract.md'] = contracts
    d = Diagram('Core の直接呼び出し'); docs['02-app-core.md'] = [d]
    for name,(file,) in CORE.items(): d.node(name,name+'\n'+JAPANESE['core'][name]+'\nCore/'+file,'部品')
    seen = set()
    for component,operation,file,line in m['calls']:
        if (component,operation) in seen: continue
        seen.add((component,operation))
        a=d.node(component,component,'部品'); b=d.node('op:'+operation,operation+'\n'+JAPANESE['operations'].get(operation,JAPANESE['values'].get(operation.split('/')[0],'操作の入口')),'操作')
        d.edge(a,b,'呼び出し Core/'+file+':'+str(line))
    flow=Diagram('画面の流れ','TB'); docs['00-flow.md']=[flow]
    for screen in m['screens']: flow.node(screen,screen+'\n'+m['screen_ja'][screen],'画面')
    for screen,states in m['audiences'].items():
        if screen not in m['screens'] or screen=='launch': continue
        if screen not in ('welcome','consent','invite_scan','setup_name','setup_avatar','setup_icon','welcome_done','blocked_access','home'): continue
        a=flow.node('state:'+screen,'アカウントの状態 '+', '.join(sorted(states)))
        conditions = {
            'welcome':'ログイン情報なし / unauthorized で消去',
            'consent':'unregistered かつ consented=false、または consent_required',
            'invite_scan':'unregistered かつ consented=true',
            'setup_name':'setup_required / missing.first=name',
            'setup_avatar':'setup_required / missing.first=avatar',
            'setup_icon':'setup_required / missing.first=street_icon',
            'welcome_done':'active / 前の状態が setup_required',
            'home':'active / 前が setup_required でなく、welcome_done の表示中でもない',
            'blocked_access':'suspended または withdrawn'}
        flow.edge(a,flow.node(screen,screen),conditions[screen])
    refresh=flow.node('refresh','起動・foreground・account 合図・membership_required・ログイン／同意／設定成功で account_access を取り直す')
    flow.edge(flow.node('launch','launch'),refresh,'起動')
    for screen in ('auth_code','review_login','consent','setup_name','setup_avatar','setup_icon'):
        flow.edge(flow.node(screen,screen),refresh,'ログイン・同意・設定の操作が成功したら再取得')
    for screen in ('consent','invite_scan','setup_name','setup_avatar','setup_icon','welcome_done','blocked_access','home'):
        flow.edge(refresh,flow.node('state:'+screen,'アカウントの状態'),'取得成功時の状態')
    failed=flow.node('failed','取得失敗：行き先を保持して st.offline。unauthorized はログイン情報を消す')
    flow.edge(refresh,failed,'取得失敗')
    flow.edge(flow.node('welcome_done','welcome_done'),flow.node('home','home'),'待機完了（DeviceRules.welcomeDuration）')
    for screen,origin in m['flows']:
        if screen=='op_*' or not origin: continue
        origins = list(dict.fromkeys(k.split('.')[0] for k in re.findall(r'\b[a-z_][a-z_0-9.]*\b',origin) if k.split('.')[0] in m['screens']))
        if origins:
            for source in origins: flow.edge(flow.node(source,source),flow.node(screen,screen),'spec/05 §2：'+origin)
        else:
            a=flow.node('origin:'+screen,origin); flow.edge(a,flow.node(screen,screen),'spec/05 §2 の入口・条件')
    for e in m['edges']:
        if e.category!='画面': continue
        a=flow.node(e.key.split('.')[0],e.key.split('.')[0],'画面'); b=flow.node(e.target,target_label(e,m),'画面')
        flow.edge(a,b,e.key+' / '+e.label)
    return docs


def generate(out, root=ROOT):
    out=Path(out); out.mkdir(parents=True,exist_ok=True)
    m=read_model(root); details=operation_details(m)
    m['details']=details
    m['inputs'],m['outputs']=schemas(m,details)
    m['edges']=[e for row in m['rows'] for e in item_edges(row,m)]
    m['calls']=core_calls(root); m['audiences']=audiences(m,root)
    device=(root/'spec/06-device.md').read_text()
    m['device_titles']={a:b for a,b in re.findall(r'^#{2,3} ([\d-]+)\. (.+)',device,re.M)}
    m['findings']=check(m,root); docs=diagrams(m); stats={}
    for name,ds in sorted(docs.items()):
        (out/name).write_text('# '+name.removesuffix('.md')+'\n\n'+LEGEND+'\n'+'\n'.join(d.markdown() for d in ds))
        stats[name]=[(d.title,len(d.nodes),len(d.links)) for d in ds]
    counts=Counter(f[0] for f in m['findings'])
    report='# つながりの照合\n\n'+LEGEND+'\n不一致・接続先を特定できない参照を一覧にする。仕様の正誤は決めない。\n\n'
    report+='A: 全キーの接続先、B: 入出力の各段、C: 誤りの語、D: アカウントの状態、E: 画面キー、F: Core の直接呼出し・端末の手順。\n\n'
    report+='§5 にあるキーは §5 を使い、§5 にないキーは元の列を使う。省略された操作名は推測しない。D はアカウントの状態を照合し、本人・ホスト・同じセッション・投稿制限・審査用など実行時の条件を満たすかは未確認。Core 図はコメントを除いた直接呼び出しだけを載せ、注入された処理の呼出先は推測しない。Mermaid は生成構文と参照整合性をテストする。外部レンダラーでの表示は未確認。\n\n'
    report+=' | '.join(f'{c}: {counts[c]}' for c in 'ABCDEF')+'\n\n| 番号 | 確かめ | キー | つながる先 | 何が合わないか | spec のどこ |\n| --- | --- | --- | --- | --- | --- |\n'
    for i,f in enumerate(m['findings'],1): report+='| '+str(i)+' | '+' | '.join(str(v).replace('|','／').replace('\n',' ') for v in f)+' |\n'
    report+='\n## 図の数\n\n| ファイル | 図 | ノード | 線 |\n| --- | --- | --- | --- |\n'
    for name,ds in stats.items():
        for title,n,e in ds: report+=f'| {name} | {title} | {n} | {e} |\n'
    (out/'checks.md').write_text(report)
    return m,stats


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=Path,default=ROOT/'design/interface')
    args=parser.parse_args(); model,stats=generate(args.output)
    for name,ds in stats.items(): print(f'{name}: {sum(n for _,n,_ in ds)} ノード / {sum(e for _,_,e in ds)} 線（{len(ds)}図）')
    counts=Counter(f[0] for f in model['findings'])
    print(' / '.join(f'{c}: {counts[c]}' for c in 'ABCDEF'))
