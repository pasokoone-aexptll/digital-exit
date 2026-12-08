#!/usr/bin/env python3
"""P-17: 標準ライブラリだけで private WebSocket と HTTP の実入口を検証。"""
import base64
import concurrent.futures
import hashlib
import hmac
import json
import os
from pathlib import Path
import socket
import struct
import subprocess
import time
import urllib.parse
import urllib.request
import uuid

ROOT = Path(__file__).resolve().parent.parent
STATUS = json.loads(subprocess.check_output(['npx','--no-install','supabase','status','-o','json'],cwd=ROOT/'backend',stderr=subprocess.DEVNULL))
assert STATUS['API_URL']=='http://127.0.0.1:56321'
COUNT=0
PEOPLE=[str(uuid.uuid4()) for _ in range(5)]
SOCKETS=[]

def check(ok,label):
    global COUNT
    if not ok:
        raise AssertionError(label)
    COUNT+=1
    print(f'ok {COUNT} - {label}',flush=True)

def sql(statement,admin=False):
    p=subprocess.run(['docker','exec','-i','supabase_db_digital-exit','psql','-d','postgres','-U','supabase_admin' if admin else 'postgres','-At','-v','ON_ERROR_STOP=1'],input=statement,text=True,capture_output=True)
    if p.returncode:
        raise RuntimeError('P-17 SQL 失敗（鍵・データは表示しない）')
    return p.stdout.strip()

def b64(value):
    return base64.urlsafe_b64encode(json.dumps(value).encode()).decode().rstrip('=')

def token(person):
    data=b64({'alg':'HS256','typ':'JWT'})+'.'+b64({'sub':person,'session_id':person,'role':'authenticated','exp':int(time.time())+600})
    return data+'.'+base64.urlsafe_b64encode(hmac.new(STATUS['JWT_SECRET'].encode(),data.encode(),hashlib.sha256).digest()).decode().rstrip('=')

TOKENS=[token(p) for p in PEOPLE]
C=json.loads(sql('select private.constants();'))
STREETS=json.loads(sql('select json_agg(s) from private.streets s;'))
STREET=next(s['id'] for s in STREETS if not s['review'])
REVIEW=next(s['id'] for s in STREETS if s['review'])
GAP=C['signal_seconds']
SNAPSHOT=base64.b64encode(json.dumps(STREETS).encode()).decode()

def rpc(op,payload=None,person=0):
    req=urllib.request.Request(STATUS['API_URL']+'/rest/v1/rpc/street_api',data=json.dumps({'operation':op,'payload':payload or {}}).encode(),headers={'apikey':STATUS['ANON_KEY'],'Authorization':'Bearer '+TOKENS[person],'Content-Type':'application/json'})
    with urllib.request.urlopen(req,timeout=15) as response:
        check(response.status==200,op+' HTTP 成功')
        return json.load(response)

class WS:
    def __init__(self,jwt):
        self.sock=socket.create_connection(('127.0.0.1',56321),timeout=10)
        SOCKETS.append(self)
        self.stream=self.sock.makefile('rb')
        self.jwt=jwt
        self.ref=0
        key=base64.b64encode(os.urandom(16)).decode()
        path='/realtime/v1/websocket?'+urllib.parse.urlencode({'apikey':STATUS['ANON_KEY'],'vsn':'1.0.0'})
        self.sock.sendall((f'GET {path} HTTP/1.1\r\nHost: 127.0.0.1:56321\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n').encode())
        status=self.stream.readline()
        headers={}
        while True:
            line=self.stream.readline()
            if line==b'\r\n': break
            k,v=line.decode().split(':',1)
            headers[k.lower()]=v.strip()
        expected=base64.b64encode(hashlib.sha1((key+'258EAFA5-E914-47DA-95CA-C5AB0DC85B11').encode()).digest()).decode()
        if b' 101 ' not in status or headers.get('sec-websocket-accept')!=expected:
            raise RuntimeError('WebSocket handshake 失敗')
    def frame(self,data,opcode=1):
        mask=os.urandom(4)
        n=len(data)
        length=bytes([n|128]) if n<126 else (bytes([126|128])+struct.pack('!H',n) if n<65536 else bytes([127|128])+struct.pack('!Q',n))
        self.sock.sendall(bytes([128|opcode])+length+mask+bytes(v^mask[i%4] for i,v in enumerate(data)))
    def send(self,topic,event,payload):
        self.ref+=1
        self.frame(json.dumps({'topic':topic,'event':event,'payload':payload,'ref':str(self.ref)}).encode())
        return str(self.ref)
    def read(self):
        while True:
            head=self.stream.read(2)
            if len(head)!=2: raise RuntimeError('WebSocket が閉じた')
            opcode=head[0]&15
            n=head[1]&127
            if n==126: n=struct.unpack('!H',self.stream.read(2))[0]
            elif n==127: n=struct.unpack('!Q',self.stream.read(8))[0]
            data=self.stream.read(n)
            if opcode==9:
                self.frame(data,10)
                continue
            if opcode==1: return json.loads(data)
            if opcode==8: raise RuntimeError('WebSocket close')
    def join(self,topic):
        ref=self.send('realtime:'+topic,'phx_join',{'config':{'broadcast':{'ack':False,'self':False},'presence':{'enabled':False},'private':True},'access_token':self.jwt})
        while True:
            m=self.read()
            if m.get('event')=='phx_reply' and m.get('ref')==ref:
                return m['payload']['status']=='ok'
    def broadcast(self,what):
        while True:
            m=self.read()
            if m.get('event')=='broadcast' and m['payload'].get('event')=='changed' and m['payload']['payload'].get('what')==what:
                payload=m['payload']['payload']
                check(payload.get('type')=='changed' and set(payload)<= {'type','what','id'},what+' 本文・人の情報なし')
                if 'id' in payload: uuid.UUID(payload['id'])
                return m
    def close(self):
        self.stream.close()
        self.sock.close()

JOBS=sql("select coalesce(string_agg(jobid::text,','),'') from cron.job where active and (jobname like 'p16-%' or jobname='p17-signals');")
ids=','.join("'"+p+"'" for p in PEOPLE)
try:
    sql("select cron.alter_job(jobid,active:=false) from cron.job where jobname like 'p16-%' or jobname='p17-signals';")
    for n,uid in enumerate(PEOPLE):
        sql(f"insert into auth.users(id) values('{uid}'); insert into auth.sessions(id,user_id) values('{uid}','{uid}');")
        if n==4: continue
        street=REVIEW if n==3 else STREET
        sql(f"""insert into private.members(id,review,operator) values('{uid}',{str(n==3).lower()},{str(n==2).lower()});
        insert into private.consents values('{uid}','18_plus',false,(select version from private.policy),now());
        insert into private.profiles(id,name,name_normalized,avatar_path) values('{uid}','試験','{uid}','{uid}/avatar.jpg');
        insert into private.street_icons(owner_id,street_id,path,published,published_at) values('{uid}','{street}','{uid}/icon.jpg',true,now());""")
    cases=[
        (0,'street:'+STREET,True,'利用中'),(0,'street:'+REVIEW,False,'本番から審査用'),
        (3,'street:'+REVIEW,True,'審査用本人'),(3,'street:'+STREET,False,'審査用から本番'),
        (2,'street:'+REVIEW,False,'運営から審査用'),(4,'street:'+STREET,False,'非会員'),
        (4,'user:'+PEOPLE[4],False,'非会員の本人宛て'),(0,'user:'+PEOPLE[1],False,'他人宛て'),
        (0,'street:'+str(uuid.uuid4()),False,'存在しない街')]
    def try_join(case):
        person,topic,expected,label=case
        client=WS(TOKENS[person])
        return client,client.join(topic)==expected,label
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(cases)) as pool:
        for client,ok,label in pool.map(try_join,cases):
            check(ok,label+' private join');client.close();SOCKETS.remove(client)
    # P-18: JWT の期限内でも、新しい接続は現在のセッションと会員状態で判定。
    for change in ["delete from auth.sessions where id='{uid}'",
                   "update private.members set withdrawn_at=now() where id='{uid}'",
                   "update private.members set suspended_at=now() where id='{uid}'"]:
        sql(change.format(uid=PEOPLE[1]))
        for topic in ['street:'+STREET,'user:'+PEOPLE[1]]:
            denied=WS(TOKENS[1]);check(not denied.join(topic),'P-18: 失効・退会・停止の新規接続拒否');denied.close();SOCKETS.remove(denied)
        sql(f"insert into auth.sessions(id,user_id) values('{PEOPLE[1]}','{PEOPLE[1]}') on conflict do nothing; update private.members set withdrawn_at=null,suspended_at=null where id='{PEOPLE[1]}';")
    anon=WS(STATUS['ANON_KEY']);check(not anon.join('street:'+STREET),'未ログイン private join 拒否');anon.close();SOCKETS.remove(anon)
    # 以前の試験・初期設定の合図を接続前に消費し、実操作の合図だけを受信する。
    sql('select private.signal_flush();')
    time.sleep(GAP)
    sql('select private.signal_flush();')
    ws=WS(TOKENS[0]);check(ws.join('street:'+STREET),'街へ実接続');check(ws.join('user:'+PEOPLE[0]),'本人へ実接続')
    other=WS(TOKENS[1]);check(other.join('user:'+PEOPLE[1]),'相手の本人チャンネルへ実接続')
    # HTTP の実操作から配信。順番・本文の保証に依存せず種類を検査する。
    prepared=rpc('command_prepare',{'kind':'pin_create'})['id']
    sql('''update private.streets set area_version=1,area_xy='[{"x":-100,"y":-100},{"x":100,"y":-100},{"x":100,"y":100},{"x":-100,"y":100}]';''')
    lat,lon=36,139.833333333333
    rpc('command_execute',{'id':prepared,'body':{'body':'試験の本文','place':{'lat':lat,'lon':lon},'duration_min':C['pin_durations_min'][0],'recruiting':False}})
    sql('select private.signal_flush();');ws.broadcast('pin')
    rpc('block_set',{'id':PEOPLE[1],'blocked':True})
    sql('select private.signal_flush();');ws.broadcast('visibility');other.broadcast('visibility')
    sql(f"select private.notification_create('{PEOPLE[0]}','report_handled'); select private.signal_flush();")
    ws.broadcast('notification')
    rpc('op_member_restrict',{'id':PEOPLE[0],'until':None,'reason':'試験'},person=2)
    rpc('op_member_suspend',{'id':PEOPLE[0],'suspended':True,'reason':'試験'},person=2)
    time.sleep(GAP);sql('select private.signal_flush();');ws.broadcast('account')
    denied=WS(TOKENS[0]);check(not denied.join('street:'+STREET),'利用停止後の新規接続拒否');denied.close();SOCKETS.remove(denied)
    rpc('op_member_suspend',{'id':PEOPLE[0],'suspended':False,'reason':'試験'},person=2)
    # 本物の realtime.send を例外に置換し、同一トランザクション内で実入口を実行。
    # superuser はローカル試験だけ。必ず rollback で元の定義・操作を戻す。
    check(sql(f"""begin;
    create temporary sequence p17_attempts;
    grant usage,select on sequence p17_attempts to postgres;
    create or replace function realtime.send(payload jsonb,event text,topic text,private boolean default true) returns void language plpgsql as $$ begin perform nextval('pg_temp.p17_attempts'); raise exception 'p17 fault'; end $$;
    do $$ begin if not exists(select 1 from private.blocks where blocker_id='{PEOPLE[0]}' and blocked_id='{PEOPLE[1]}') then raise exception 'p17 fixture missing'; end if; end $$;
    set local role postgres;
    select set_config('request.jwt.claims',jsonb_build_object('sub','{PEOPLE[0]}','session_id','{PEOPLE[0]}','role','authenticated')::text,true) is not null;
    select public.street_api('block_set',jsonb_build_object('id','{PEOPLE[1]}','blocked',false)) is not null;
    delete from private.signal_pending where topic in ('user:{PEOPLE[0]}','user:{PEOPLE[1]}');
    select private.signal_flush();
    select not exists(select 1 from private.blocks where blocker_id='{PEOPLE[0]}' and blocked_id='{PEOPLE[1]}') and (select is_called from pg_temp.p17_attempts);
    rollback;""",admin=True).splitlines()[-2]=='t','realtime.send 例外でも実入口の操作が成功')
    # Cron の実起動からも配信されることを確認。
    cronws=WS(TOKENS[0]);check(cronws.join('street:'+STREET),'Cron 検証の新規接続')
    time.sleep(GAP)
    sql(f"delete from private.signal_pending where topic='street:{STREET}' and what='chat'; select private.signal_changed('street:{STREET}','chat'); select cron.alter_job(jobid,active:=true) from cron.job where jobname='p17-signals';")
    cronws.broadcast('chat')
    check(sql("select active from cron.job where jobname='p17-signals';")=='t','Cron による配信を実受信')
finally:
    for ws in SOCKETS: ws.close()
    sql("select cron.alter_job(jobid,active:=false) from cron.job where jobname='p17-signals';")
    sql(f"""delete from private.operator_log where operator_id in ({ids});
    delete from private.blocks where blocker_id in ({ids}) or blocked_id in ({ids});
    delete from private.notifications where recipient_id in ({ids});
    delete from private.attendances where person_id in ({ids});
    delete from private.pins where host_id in ({ids});
    delete from private.commands where person_id in ({ids});
    delete from private.rate_counters where person_id in ({ids});
    delete from private.pin_daily_counts where person_id in ({ids});
    delete from private.restrictions where id in ({ids});
    delete from private.street_icons where owner_id in ({ids});
    delete from private.profiles where id in ({ids});
    delete from private.members where id in ({ids});
    delete from auth.users where id in ({ids});
    select private.signal_flush();""")
    sql(f"""update private.streets s set area_version=x.area_version,area_xy=x.area_xy from jsonb_populate_recordset(null::private.streets,convert_from(decode('{SNAPSHOT}','base64'),'UTF8')::jsonb) x where s.id=x.id;""")
    if JOBS: sql(f'select cron.alter_job(jobid,active:=true) from cron.job where jobid in ({JOBS});')
print(f'P-17 HTTP / WebSocket {COUNT}/{COUNT} 成功')
