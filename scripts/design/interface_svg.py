#!/usr/bin/env python3
"""仕様の項目・契約と、コードを読んだ対応表から編集可能な SVG を生成する。

実行: python3 scripts/design/interface_svg.py
テスト: python3 -B -m unittest discover -s scripts/design -p 'test_*.py'
対応表 CORE / DEVICE_REFS は実装の変更時に見直す。仕様の表は毎回読む。
"""
from pathlib import Path
import re
import unicodedata
import xml.etree.ElementTree as ET

import argparse

ROOT = Path(__file__).resolve().parents[2]
NS = 'http://www.w3.org/2000/svg'
ET.register_namespace('', NS)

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

# コードを読んだ手書きの対応表。メソッド名は実装そのもの。間接呼出しは明示。
# 名前: (ファイル, 読む状態, 呼ぶ動作, 契約の操作)
CORE = {
 'AuthSession': ('AuthSession.swift', 'current() / identityGeneration()・observeIdentity / observeToken', 'sendCode(email:) / login(email:code:) / loginReview(email:password:) / changeEmail / verifyEmailChange / authorize / serverLogout / clear', ['Auth']),
 'AccountRouter': ('AccountRouter.swift', 'destination / account / stateKey（st.offline）', 'start / foreground / accountSignal / refresh', ['account_access']),
 'CommandClient': ('Commands.swift', 'submit の結果・restore の ID 別結果（公開状態なし）', 'submit(kind:body:) / restore / cancel。復元は結果確認だけ', ['command_prepare','command_execute','command_status','command_cancel']),
 'LogoutCoordinator': ('Commands.swift', 'logout の成功・失敗（公開状態なし）', 'logout：removePush → exitVisit → Auth.serverLogout → IntentStore.erase → Auth.clear', ['push_registration','visit_end','Auth']),
 'IntentStore': ('IntentStore.swift', 'read → IntentRecord（試み・滞在・番号・退出・モード・受付・未送信点・stickerID）', 'update / replace / nextObservation / save / removeCommand / erase / invalidate。直接通信なし', []),
 'ServerClock': ('ServerClock.swift', 'now() / needsSynchronization()', 'synchronize / waitUntilSynchronized / invalidate', ['time']),
 'VisitCoordinator': ('Visit/VisitCoordinator.swift', 'state / entryState / messageKey / ghost / visitCount / joined / showsJoined', 'enter（入街）/ selectGhost（切替）/ exit(reason:)（退出）/ resume / invalidate', ['checkin_prepare','checkin_prepare_review','checkin_commit','checkin_result','checkin_cancel','visit_get','street_get','visit_end','presence_mode_set']),
 'LocationObserver': ('Location/LocationObserver.swift', 'state: VisitLocationState / currentPoint / area / visit', 'start / stop / receive / deadline / setSwitchingToGhost / acceptMode', ['street_get','visit_observe']),
 'PhoneLocationSource / MapLocator': ('Location/LocationSource.swift', 'LocationEvent: sample / unavailable / permissionLost / permissionRestored。MapLocator.Result: located / permissionRequired / failed', 'requestPermission / updates / suspend / stop。MapLocator.locate（現在地へ、通信なし）', []),
 'StreetProjection / StreetArea / PresencePoint': ('Location/LocationGeometry.swift', 'LocationVerdict: inside / outside / uncertain', 'project / signedDistance / verdict / choose（端末内の計算）', []),
 'PhoneNFCReader': ('Visit/NFCReader.swift', 'NFCReadResult: sticker / canceled / failed', 'read / cancel。StickerRecord.identifier で形式確認（通信なし）', []),
 'StickerWriter / PhoneNFCWriter': ('Visit/NFCWriter.swift', 'stickers / busy / messageKey。mismatch / locked / failed / canceled', 'refresh / write / invalidate。ID 記録 → 書く → 読み直す → lock → verified_locked を送信', ['op_stickers','op_sticker_step']),
 'PhonePushDevice / PushCoordinator': ('Push.swift', 'permission(request:) → Bool。destination / refreshNotifications / mapToastKey / failed', 'foreground(homeOpened:) / remove / tapped / presented / invalidate。トークンは画面に渡さない', ['push_registration']),
 'RealtimeClient / SignalState': ('Realtime.swift', 'events: connected / changed / retry。revision / notificationRevision / lastChange / notifications / offline / toastKey', 'foreground / updateAccessToken → receive。account → AccountRouter.accountSignal。notification → fetchNotifications（注入）。他 → revision 更新', ['Realtime','account_access']),
 'HTTPTransport / StreetClient / ConnectionState': ('Transport.swift', 'offline / stateKey / writeMessageKey。APIError.word / ClientFailure', 'StreetClient.call → HTTPTransport.request。401 で更新、membership_required で AccountRouter 再取得', ['street_api']),
}
DEVICE_REFS = {'6 §1': 'LogoutCoordinator', '6 §4': 'VisitCoordinator', '6 §4・§6': 'VisitCoordinator', '6 §8': 'PhoneLocationSource / MapLocator', '6 §9': 'PhoneNFCReader', '6 §10': 'PhonePushDevice / PushCoordinator', '6': 'VisitCoordinator', '6 の状態の名前': 'VisitCoordinator'}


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
        for k in keys:
            for key in concrete(k):
                rows.append(dict(key=key, meaning=meaning, source=source, section=section))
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
    flows = [(codes(cells(l)[0])[0], clean(cells(l)[2])) for l in ss[2].splitlines() if l.startswith('| `')]
    return dict(rows=list(unique.values()), titles=titles, screens=screen_names, operations=operations, labels=labels, flows=flows, cs=cs, errors=error_words, states=re.findall(r'^\| `(st\.[a-z_]+)` \| (.*?) \|',ss[0],re.M))


def targets(row, model):
    source = row['source']
    if not source.strip(): return []
    found = []
    for token in codes(source):
        head = token.split('.')[0]
        if head in model['operations']: found.append(head)
        elif '*' in head:
            found.extend(n for n in model['operations'] if n.startswith(head.rstrip('*')))
        elif head in ('pin','message','person'): found.append('型: '+head)
    if 'Auth' in source: found.append('Auth')
    if 'Storage' in source: found.append('Storage')
    if source in DEVICE_REFS: found.append(DEVICE_REFS[source])
    # 裸のフィールドは親の操作を推測しない。
    for operation in list(found):
        found.extend(name for name, (_, _, _, ops) in CORE.items() if operation in ops)
    return list(dict.fromkeys(found))

COLORS = {'value':'#EAF2FA','row':'#E6F4EE','action':'#EEE9FB','state':'#FFF2D8','component':'#F8E6ED','ref':'#F1F3F5'}
def kind(key):
    if '.st.' in key: return 'state'
    if '.act.' in key: return 'action'
    if key.startswith('cmp.'): return 'component'
    if '.row' in key: return 'row'
    return 'value'

def wrap(s, width=70):
    lines, line, n = [], '', 0
    for ch in clean(s):
        size = 2 if unicodedata.east_asian_width(ch) in 'WF' else 1
        if ch == '\n' or n + size > width:
            lines.append(line); line, n = '', 0
        if ch != '\n': line += ch; n += size
    return lines + ([line] if line else [])

def el(parent, tag, **attrs):
    return ET.SubElement(parent, '{'+NS+'}'+tag, {k.replace('_','-'): str(v) for k,v in attrs.items()})

class SVG:
    def __init__(self, title):
        self.root = ET.Element('{'+NS+'}svg', {'version':'1.1'})
        self.ids = set(); self.boxes = 0
        defs = el(self.root,'defs')
        marker = el(defs,'marker',id='arrow',viewBox='0 0 10 10',refX=9,refY=5,markerWidth=6,markerHeight=6,orient='auto-start-reverse')
        el(marker,'path',d='M 0 0 L 10 5 L 0 10 z',fill='#8794A3')
        self.text(self.root,24,35,title,22)
        legend = self.group('legend')
        for i,(k,label) in enumerate(zip(list(COLORS)[:5],['値・画像・一覧','一覧の1行','押す・入力','状態','共通部品'])):
            x=24+i*190
            el(legend,'rect',x=x,y=52,width=18,height=18,fill=COLORS[k],rx=4 if k=='action' else 0)
            self.text(legend,x+25,67,label,13)
        self.text(legend,24,94,'→ 呼ぶ / ← 読む　線は接続先。配置は仮。元が空欄・特定不能の場合は（元：未記入）。',13)
        self.text(legend,24,114,'キーの ID は画面層に一度だけ配置。参照用の箱・線は ref- / link-。文字は編集可能。',13)
    def group(self, id, parent=None):
        if id in self.ids: raise ValueError('重複 ID: '+id)
        self.ids.add(id)
        return el(parent if parent is not None else self.root,'g',id=id)
    def text(self,parent,x,y,text,size=14):
        t=el(parent,'text',x=x,y=y,font_size=size,font_family='Hiragino Sans, Yu Gothic, Noto Sans CJK JP, sans-serif',fill='#243244')
        t.text=text
    def box(self,id,x,y,w,lines,k='ref',parent=None):
        g=self.group(id,parent); h=24+len(lines)*21
        self.boxes+=1
        if k=='state':
            el(g,'polygon',points=f'{x+12},{y} {x+w-12},{y} {x+w},{y+12} {x+w},{y+h-12} {x+w-12},{y+h} {x+12},{y+h} {x},{y+h-12} {x},{y+12}',fill=COLORS[k],stroke='#A0AABA')
        else:
            el(g,'rect',x=x,y=y,width=w,height=h,rx=18 if k=='action' else 3,fill=COLORS[k],stroke='#A0AABA',stroke_width=2 if k=='component' else 1)
            if k=='row': el(g,'path',d=f'M {x+6} {y+5} V {y+h-5}',stroke='#537F71',stroke_width=3)
        for i,line in enumerate(lines): self.text(g,x+14,y+23+i*21,line,14)
        return h
    def line(self,id,x1,y1,x2,y2,read=False):
        g=self.group(id)
        el(g,'path',d=f'M {x1} {y1} C {x1+35} {y1}, {x2-35} {y2}, {x2} {y2}',fill='none',stroke='#8794A3',stroke_width=1,**{'marker-start' if read else 'marker-end':'url(#arrow)'})
    def save(self,path,w,h):
        self.root.set('width',str(round(w))); self.root.set('height',str(round(h)))
        self.root.set('viewBox',f'0 0 {round(w)} {round(h)}')
        ET.indent(self.root)
        ET.ElementTree(self.root).write(path,encoding='utf-8',xml_declaration=True)
        return self.boxes


def screen_diagrams(m,out):
    stats={}
    for section,title in m['titles'].items():
        rows=[r for r in m['rows'] if r['section']==section]
        screens=list(dict.fromkeys(r['key'].split('.')[0] for r in rows)) if section else ['cmp']
        # §2 にしかない dialog も画面枠として保持。
        if section==8: screens.append('exit_dialog')
        doc=SVG(f'画面の層 — §{1 if section==0 else "3-"+str(section)} {title}')
        x, maxh=24,0
        for screen in screens:
            sr=[r for r in rows if r['key'].startswith(screen+'.')]
            # welcome の項目が §3-2 にもあるので、定義の画面枠は最初の一度。
            frameid=screen if screen not in screen_diagrams.seen and screen!='cmp' else f'ref-frame-{screen}-{section}'
            screen_diagrams.seen.add(screen)
            prepared=[]
            for row in sr:
                ts=targets(row,m)
                direction='→' if kind(row['key'])=='action' else '←'
                source=(DEVICE_REFS.get(row['source'], clean(row['source']))) if ts else '（元：未記入）'+(' '+clean(row['source']) if row['source'] else '')
                meaning=re.sub(r'`(txt\.[a-z0-9_.*]+)`',lambda q:m['labels'].get(q[1],q[1]),row['meaning'])
                lines=[row['key']]+wrap(direction+' '+source,72)+wrap(meaning,72)
                prepared.append((row,ts,lines))
            height=sum(24+21*len(lines)+14 for _,_,lines in prepared)+165
            width=max(580,round(height/2.1))
            height=max(height,round(width*1.9))
            frame=doc.group(frameid)
            el(frame,'rect',x=x,y=150,width=width,height=height,rx=25,fill='white',stroke='#77879A',stroke_width=2)
            doc.text(frame,x+20,180,screen,20)
            refs=list(dict.fromkeys(t for _,ts,_ in prepared for t in ts))
            ref_y={t:210+i*95 for i,t in enumerate(refs)}
            y=205
            for row,ts,lines in prepared:
                h=doc.box(row['key'],x+16,y,width-32,lines,kind(row['key']),frame)
                for j,t in enumerate(ts): doc.line('link-'+row['key']+'-'+str(j),x+width-16,y+h/2,x+width+65,ref_y[t]+24,kind(row['key'])!='action')
                y+=h+14
            if screen=='exit_dialog':
                doc.text(frame,x+20,y,'cmp.confirm_dialog / txt.exit.* / txt.common.cancel',14)
            if any(t in m['operations'] and (t.endswith('_get') or t.endswith('_list') or t=='account_access' or t=='op_members' or t=='op_reports') for t in refs):
                doc.text(frame,x+20,150+height-32,'共通状態: '+ ' / '.join(k for k,_ in m['states']),12)
            for i,t in enumerate(refs): doc.box(f'ref-{section}-{screen}-{i}',x+width+65,ref_y[t],410,wrap(t,48))
            maxh=max(maxh,150+height,210+len(refs)*95)
            x+=width+530
        name='10-1-common.svg' if section==0 else f'{10+section:02d}-{section}-'+ next((r['key'].split('.')[0] for r in rows),'screens')+'.svg'
        stats[name]=doc.save(out/name,max(1080,x),maxh+30)
    return stats
screen_diagrams.seen=set()


def contract_diagram(m,out):
    doc=SVG('契約の層 — spec/04 / ★ は command_prepare → command_execute の受付')
    doc.text(doc.root,24,140,'共通: unauthorized / membership_required / invalid_input / request_failed。運営: operator_required。成功は server_time 付き。',13)
    x,maxh=24,0
    groups=[(n,[(k,v) for k,v in m['operations'].items() if v[0]==n]) for n in [2,3,4,5,6,7,8,9,10,14,0,12]]
    for n,ops in groups:
        doc.text(doc.root,x,160,'受付 §0-6' if n==0 else clean(m['cs'][n].splitlines()[0]),18)
        y=185
        for name,(_,command,fields) in ops:
            lines=[name+(' ★受付' if command else '')]
            fields = dict(fields)
            if n == 14:
                extra = set()
                for paragraph in m['cs'][14].splitlines():
                    if '`'+name+'`' in paragraph:
                        extra.update(m['errors'].intersection(codes(paragraph)))
                if extra: fields['誤り'] = '、'.join(sorted(extra))
            for label,value in fields.items(): lines+=wrap(label+'：'+value,84)
            y+=doc.box('ref-operation-'+name,x,y,700,lines)+16
        maxh=max(maxh,y); x+=730
    for n,name in [(1,'Auth'),(11,'Storage'),(13,'Realtime')]:
        lines=[name+' §'+str(n)]
        body=m['cs'][n]
        if n==1: body=body.split('Auth の設定')[0]
        for line in body.splitlines()[1:]:
            if not line or line.startswith('| ---') or line=='---': continue
            lines+=wrap(clean(line.strip('|').replace('|',' / ')),84)
        h=doc.box('ref-'+name,x,185,700,lines)
        maxh=max(maxh,185+h); x+=730
    # データの形も明示し、画面の pin.* 等を操作と混同しない。
    for name,n,title in [('pin',6,'PIN の形'),('message',7,'投稿の形'),('person',0,'人の見え方')]:
        body=m['cs'][n]
        if n: text=body.split('### '+title)[1].split('### ')[0]
        else: text=next(l for l in body.splitlines() if '人の見え方（' in l)
        h=doc.box('ref-type-'+name,x,185,700,[name+'（出力の型）']+wrap(text,84)); x+=730; maxh=max(maxh,h+185)
    return doc.save(out/'01-contract.svg',x,maxh+30)


def core_diagram(m,out):
    doc=SVG('アプリの中の部品 — app/DigitalExit/Core（手書き対応表、コードにある API）')
    y=155
    refs=list(dict.fromkeys(t for v in CORE.values() for t in v[3]))
    pos={t:165+i*85 for i,t in enumerate(refs)}
    for i,(name,(file,state,action,ops)) in enumerate(CORE.items()):
        lines=[name,'Core/'+file]+wrap('← '+state,105)+wrap('→ '+action,105)
        if name=='LocationObserver':
            source=(ROOT/'app/DigitalExit/Core/Location/LocationObserver.swift').read_text().split('var messageKey')[0]
            states=[]
            for line in source.splitlines():
                if line.strip().startswith('case '):
                    for case in line.strip()[5:].split(','):
                        states.append(case.split('"')[1] if '"' in case else case.strip())
            lines+=wrap('state: '+ ' / '.join(states),105)
        h=doc.box('ref-core-'+str(i),24,y,900,lines,'component')
        for j,t in enumerate(ops): doc.line(f'link-core-{i}-{j}',924,y+h/2,1100,pos[t]+23)
        y+=h+25
    for i,t in enumerate(refs): doc.box('ref-core-op-'+str(i),1100,pos[t],440,wrap(t,52))
    doc.text(doc.root,24,y+20,'間接接続: VisitCoordinator → LocationObserver / ServerClock / CommandClient / IntentStore / NFCReading',14)
    doc.text(doc.root,24,y+45,'LocationHooks: resume / exitPending / publicObservation / notify → VisitCoordinator。SignalState は注入した取得処理を使う。',14)
    return doc.save(out/'02-app-core.svg',1580,max(y+80,len(refs)*85+200))


def flow_diagram(m,out):
    doc=SVG('画面の流れ — AccountRouter の条件と spec/05 §2 の入口')
    routes=[('ログインしていない','welcome'),('status=unregistered / consented=false','consent'),('status=unregistered / consented=true','invite_scan'),('status=consent_required','consent'),('status=setup_required / missing.first=name','setup_name'),('status=setup_required / missing.first=avatar','setup_avatar'),('status=setup_required / missing.first=street_icon','setup_icon'),('status=suspended または withdrawn','blocked_access'),('status=active / 前回 setup_required','welcome_done'),('status=active / welcome_done でない','home')]
    y=155
    for i,(condition,destination) in enumerate(routes):
        h=doc.box('ref-route-'+str(i),24,y,550,wrap('account_access: '+condition,65))
        doc.line('link-route-'+str(i),574,y+h/2,900,y+h/2)
        doc.box('ref-destination-'+str(i),900,y,400,[destination])
        y+=h+30
    doc.text(doc.root,24,y+15,'起動・foreground・account 合図・membership_required・ログイン/同意/設定の成功 → refresh',14)
    doc.text(doc.root,24,y+40,'取得失敗: 行き先を保持し st.offline。unauthorized: Auth.clear → welcome。welcome_done: 待機後 home。',14)
    y+=85
    for i,(screen,origin) in enumerate(m['flows']):
        if screen=='op_*': continue
        label=origin or ('cmp.tab_bar: tab.'+screen if screen in ['home','map','inbox','settings'] else '入口の記載なし')
        h=doc.box('ref-origin-'+str(i),24,y,550,wrap(label,65))
        doc.line('link-flow-'+str(i),574,y+h/2,900,y+h/2)
        doc.text(doc.root,610,y+h/2-8,'条件・押した項目 →',13)
        doc.box('ref-screen-'+screen,900,y,400,[screen])
        y+=h+24
    for screen in (s for s in m['screens'] if s.startswith('op_')):
        doc.box('ref-screen-'+screen,900,y,400,[screen]); doc.text(doc.root,24,y+25,'運営 / §3-12（入口の個別指定なし）: '+screen,14); doc.line('link-'+screen,574,y+25,900,y+25); y+=80
    # 項目に書かれた → の先だけを追加（任意の行を押せるとは推測しない）。
    for i,row in enumerate(m['rows']):
        destinations = re.findall(r'→\s*`([a-z_]+)`', row['meaning'])
        for j,destination in enumerate(destinations):
            if destination not in m['screens']: continue
            h=doc.box(f'ref-action-origin-{i}-{j}',24,y,550,[row['key'].split('.')[0]])
            doc.line(f'link-action-{i}-{j}',574,y+h/2,900,y+h/2)
            for k,line in enumerate(wrap(row['key'],35)):
                doc.text(doc.root,595,y-8+k*16,line,12)
            doc.box(f'ref-action-target-{i}-{j}',900,y,400,[destination])
            y+=h+65
    return doc.save(out/'00-flow.svg',1340,y+25)


def generate(out,root=ROOT):
    out=Path(out); out.mkdir(parents=True,exist_ok=True)
    m=read_model(root)
    screen_diagrams.seen=set()
    stats={'00-flow.svg':flow_diagram(m,out),'01-contract.svg':contract_diagram(m,out),'02-app-core.svg':core_diagram(m,out)}
    stats.update(screen_diagrams(m,out))
    return m,stats

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=Path,default=ROOT/'design/interface')
    args=parser.parse_args()
    model,stats=generate(args.output)
    for name,count in stats.items(): print(f'{name}: {count} 箱（枠・凡例を除く、参照を含む）')
    unresolved=[r for r in model['rows'] if not targets(r,model)]
    print(f'元を特定できない項目: {len(unresolved)}')
    for section in model['titles']:
        keys=[r['key'] for r in unresolved if r['section']==section]
        print(f'§{section}: '+', '.join(keys))
