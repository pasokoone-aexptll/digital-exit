begin;
select no_plan();
insert into auth.users(id) values ('05000000-0000-0000-0000-000000000001'),('05000000-0000-0000-0000-000000000002');
insert into auth.sessions(id,user_id) select id,id from auth.users where id::text like '05000000%';
create function pg_temp.login(person text default '05000000-0000-0000-0000-000000000001') returns void language sql as $$
 select set_config('request.jwt.claims',jsonb_build_object('sub',person,'session_id',person,'role','authenticated')::text,true);
$$;
create function pg_temp.gates() returns setof text language plpgsql as $$
declare op text; state text; begin
 foreach state in array array['anonymous','unregistered','consent_required','setup_required','suspended','withdrawn'] loop
  perform pg_temp.login();
  if state='anonymous' then perform set_config('request.jwt.claims','{}',true); end if;
  if state='consent_required' then insert into private.members(id) select id from auth.users where id::text like '05000000%'; end if;
  if state='setup_required' then insert into private.consents select id,'18_plus',false,(select version from private.policy),now() from private.members where id::text like '05000000%'; end if;
  if state='suspended' then update private.members set suspended_at=now() where id::text like '05000000%'; end if;
  if state='withdrawn' then update private.members set withdrawn_at=now() where id::text like '05000000%'; end if;
  foreach op in array array['command_prepare','command_execute','command_status','command_cancel'] loop
   return next throws_ok(format('select public.street_api(%L,''{}'')',op),case when state='anonymous' then 'PT401' else 'PT403' end,
    case when state='anonymous' then 'unauthorized' else 'membership_required' end,state||' '||op);
  end loop;
 end loop;
end $$;
select * from pg_temp.gates();
update private.members set suspended_at=null,withdrawn_at=null where id::text like '05000000%';
insert into private.profiles(id,name,avatar_path) select id,id::text,'fixture/avatar.jpg' from private.members where id::text like '05000000%';
insert into private.street_icons(owner_id,street_id,path,published) select m.id,s.id,'fixture/icon.jpg',true from private.members m cross join private.streets s where m.id::text like '05000000%' and not s.review;
select pg_temp.login();

create function pg_temp.inputs() returns setof text language plpgsql as $$
declare op text; p jsonb; begin
 foreach op in array array['command_prepare','command_execute','command_status','command_cancel'] loop
  foreach p in array array['null'::jsonb,'[]','1','true','"text"','{"unknown":true}','{}',jsonb_build_object('x',repeat('😀',(private.constants()->>'payload_bytes')::int))] loop
   return next throws_ok(format('select public.street_api(%L,%L)',op,p),'PT422','invalid_input',op||' 入力検証');
  end loop;
 end loop;
 foreach p in array array['null'::jsonb,'1','[]','"unknown"'] loop
  return next throws_ok(format('select public.street_api(''command_prepare'',%L)',jsonb_build_object('kind',p)),'PT422','invalid_input','kind の型・値');
 end loop;
 foreach op in array array['command_execute','command_status','command_cancel'] loop
  foreach p in array array['null'::jsonb,'1','[]','"invalid"','"05000000-0000-0000-0000-00000000000A"'] loop
   return next throws_ok(format('select public.street_api(%L,%L)',op,jsonb_build_object('id',p,'body','{}'::jsonb)-case when op='command_execute' then 'unused' else 'body' end),'PT422','invalid_input','id の型・形');
  end loop;
 end loop;
end $$;
select * from pg_temp.inputs();
create temp table receipts(label text primary key, payload jsonb);
insert into receipts select kind,public.street_api('command_prepare',jsonb_build_object('kind',kind)) from private.command_handlers();
select is((select count(*)::int from receipts),7,'7種類の受付');
select ok(bool_and(payload->>'server_time' ~ '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$' and payload->>'accept_until' ~ '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$'),'時刻の形') from receipts;
select ok(bool_and(abs(extract(epoch from ((payload->>'accept_until')::timestamptz-(payload->>'server_time')::timestamptz))-(private.constants()->>'command_lifetime_seconds')::int)<0.1),'受付の有効時間') from receipts;
create function pg_temp.payload(label text, body jsonb default '{}'::jsonb) returns jsonb language sql as $$
 select jsonb_build_object('id',payload->'id','body',body) from receipts where label=$1;
$$;
select throws_ok(format('select public.street_api(''command_execute'',%L)',pg_temp.payload(label)),'PT503','request_failed','未登録の処理 '||label) from receipts where label in (select kind from private.command_handlers() where execute_function is null);
select ok((select bool_and(completed_at is null and result is null and body_hash is null) from private.commands),'未登録は未完了');
select is(public.street_api('command_status',pg_temp.payload('pin_create')-'body')-'server_time','{"completed":false,"result":null,"expired":false,"canceled":false}'::jsonb,'未完了 status');
select pg_temp.login('05000000-0000-0000-0000-000000000002');
select throws_ok(format('select public.street_api(%L,%L)',op,case when op='command_execute' then pg_temp.payload('pin_create') else pg_temp.payload('pin_create')-'body' end),'PT404','not_found','他人の受付 '||op) from unnest(array['command_execute','command_status','command_cancel']) op;
select pg_temp.login();
select throws_ok(format('select public.street_api(%L,%L)',op,jsonb_build_object('id','05000000-0000-0000-0000-000000000099')||case when op='command_execute' then '{"body":{}}'::jsonb else '{}'::jsonb end),'PT404','not_found','存在しない受付 '||op) from unnest(array['command_execute','command_status','command_cancel']) op;

-- 試験用の処理・結果はこのトランザクションだけ。末尾の rollback で登録も戻る。
create temp table effects(id uuid primary key, revision int not null);
create function pg_temp.execute_fixture(person uuid, body jsonb) returns uuid language plpgsql as $$
declare result uuid; begin
 insert into pg_temp.effects values(gen_random_uuid(),1) returning id into result;
 if body ? 'fail' then perform private.fail('content_blocked'); end if;
 return result;
end $$;
create function pg_temp.result_fixture(person uuid, result uuid) returns jsonb language sql as $$
 select coalesce((select jsonb_build_object('id',id,'revision',revision) from pg_temp.effects where id=result),jsonb_build_object('id',result,'deleted',true));
$$;
create or replace function private.command_handlers() returns table(kind text,execute_function regproc,result_function regproc)
language sql immutable security definer set search_path='' as $$
 select k,case when k='pin_create' then 'pg_temp.execute_fixture'::regproc end,
 case when k='pin_create' then 'pg_temp.result_fixture'::regproc end
 from unnest(array['invite_create','chat_send','pin_create','pin_edit','pin_delete','pin_attend','sticker_create']) k;
$$;
select throws_ok(format('select public.street_api(''command_execute'',%L)',pg_temp.payload('pin_create','{"fail":true}')),'PT422','content_blocked','種類別の誤り');
select is((select count(*)::int from pg_temp.effects),0,'種類別の書き込みも rollback');
select ok((select completed_at is null and body_hash is null and result is null from private.commands where id=(pg_temp.payload('pin_create')->>'id')::uuid),'誤りでは完了しない');
select throws_ok(format('select public.street_api(''command_execute'',%L)',pg_temp.payload('pin_create',v)),'PT422','invalid_input','body の型') from unnest(array['null'::jsonb,'[]','1','"text"']) v;
insert into receipts values('first',public.street_api('command_execute',pg_temp.payload('pin_create','{"b":2,"a":1}')));
select is(public.street_api('command_execute',pg_temp.payload('pin_create','{ "a":1, "b":2 }'))-'server_time',(select payload-'server_time' from receipts where label='first'),'JSON の順序と空白に依存しない再送');
select is((select count(*)::int from pg_temp.effects),1,'処理は1回');
select is((select body_hash from private.commands where kind='pin_create'),extensions.digest('{"a":1,"b":2}'::jsonb::text,'sha256'),'jsonb 文字列の SHA-256');
select is((select result::text from private.commands where kind='pin_create'),(select payload->>'id' from receipts where label='first'),'保存する結果は ID');
select throws_ok(format('select public.street_api(''command_execute'',%L)',pg_temp.payload('pin_create','{"a":2,"b":2}')),'PT409','body_mismatch','異なる body');
update pg_temp.effects set revision=2;
select is(public.street_api('command_execute',pg_temp.payload('pin_create','{"a":1,"b":2}'))->'revision','2'::jsonb,'再送は今の内容');
update private.commands set accept_until=clock_timestamp()-interval '1 second';
select is(public.street_api('command_execute',pg_temp.payload('pin_create','{"a":1,"b":2}'))->'revision','2'::jsonb,'完了済みは期限後も再送');
select throws_ok(format('select public.street_api(''command_execute'',%L)',pg_temp.payload('pin_create','{"other":true}')),'PT409','body_mismatch','期限後も異なる body は拒否');
select is(public.street_api('command_status',pg_temp.payload('pin_create')-'body')-'server_time',jsonb_build_object('completed',true,'result',jsonb_build_object('id',(select id from pg_temp.effects),'revision',2),'expired',true,'canceled',false),'完了・期限後 status');
select is(public.street_api('command_cancel',pg_temp.payload('pin_create')-'body')-'server_time',jsonb_build_object('completed',true,'result',jsonb_build_object('id',(select id from pg_temp.effects),'revision',2)),'完了後の取り消しは結果');
select ok((select canceled_at is null from private.commands where kind='pin_create'),'完了済みを取り消さない');
delete from pg_temp.effects;
select is(public.street_api('command_execute',pg_temp.payload('pin_create','{"a":1,"b":2}'))-'server_time',jsonb_build_object('id',(select payload->'id' from receipts where label='first'),'deleted',true),'消えた結果');
select throws_ok(format('select public.street_api(''command_execute'',%L)',pg_temp.payload('chat_send')),'PT409','attempt_expired','未完了の期限切れ');
select is(public.street_api('command_status',pg_temp.payload('chat_send')-'body')-'server_time','{"completed":false,"result":null,"expired":true,"canceled":false}'::jsonb,'期限切れ status');
insert into receipts values('cancel',public.street_api('command_prepare','{"kind":"pin_create"}'));
select is(public.street_api('command_cancel',pg_temp.payload('cancel')-'body')-'server_time','{"completed":false,"canceled":true}'::jsonb,'取り消し');
select is(public.street_api('command_cancel',pg_temp.payload('cancel')-'body')-'server_time','{"completed":false,"canceled":true}'::jsonb,'取り消しの再送');
select throws_ok(format('select public.street_api(''command_execute'',%L)',pg_temp.payload('cancel')),'PT409','attempt_expired','取り消し後は実行不可');
select is(public.street_api('command_status',pg_temp.payload('cancel')-'body')-'server_time','{"completed":false,"result":null,"expired":false,"canceled":true}'::jsonb,'取り消し status');
update private.commands set accept_until=clock_timestamp()-interval '1 second' where id=(pg_temp.payload('cancel')->>'id')::uuid;
select is(public.street_api('command_status',pg_temp.payload('cancel')-'body')-'server_time','{"completed":false,"result":null,"expired":true,"canceled":true}'::jsonb,'取り消し後の期限切れ status');
select lives_ok(format('select public.street_api(''command_cancel'',%L)',pg_temp.payload('chat_send')-'body'),'期限切れでも取り消せる');
-- 投稿制限は受付自体を止めない。
insert into private.restrictions values('05000000-0000-0000-0000-000000000001',now()+interval '1 day');
insert into receipts values('restricted',public.street_api('command_prepare','{"kind":"pin_create"}'));
select lives_ok(format('select public.street_api(''command_execute'',%L)',pg_temp.payload('restricted')),'制限中 execute');
select lives_ok(format('select public.street_api(''command_status'',%L)',pg_temp.payload('restricted')-'body'),'制限中 status');
select lives_ok(format('select public.street_api(''command_cancel'',%L)',pg_temp.payload('restricted')-'body'),'制限中 cancel');
select ok(exists(select 1 from receipts where label='restricted'),'制限中 prepare');

create function pg_temp.rate_test() returns setof text language plpgsql as $$
declare n int; before_count int; begin
 delete from private.rate_counters;
 for n in 1..(private.constants()->>'command_rate_limit')::int loop
  perform public.street_api('command_prepare',jsonb_build_object('kind',case when n%2=0 then 'pin_create' else 'chat_send' end));
 end loop;
 return next is((select count(*)::int from private.rate_counters),(private.constants()->>'command_rate_limit')::int,'全種類を合算し上限まで成功');
 select count(*) into before_count from private.commands;
 return next throws_ok($q$select public.street_api('command_prepare','{"kind":"invite_create"}')$q$,'PT429','rate_limited','直近の上限超過');
 return next is((select count(*)::int from private.commands),before_count,'拒否では受付を作らない');
 perform pg_temp.login('05000000-0000-0000-0000-000000000002');
 return next lives_ok($q$select public.street_api('command_prepare','{"kind":"invite_create"}')$q$,'他人の回数を数えない');
 perform pg_temp.login();
 update private.rate_counters set created_at=clock_timestamp()-make_interval(secs=>(private.constants()->>'command_rate_window_seconds')::int);
 return next lives_ok($q$select public.street_api('command_prepare','{"kind":"invite_create"}')$q$,'窓の外は数えない');
end $$;
select * from pg_temp.rate_test();

create function pg_temp.size_test() returns setof text language plpgsql as $$
declare p jsonb; begin
 p:=pg_temp.payload('restricted',jsonb_build_object('padding',''));
 p:=jsonb_set(p,'{body,padding}',to_jsonb(repeat('a',(private.constants()->>'payload_bytes')::int-octet_length(p::text))));
 return next throws_ok(format('select public.street_api(''command_execute'',%L)',p),'PT409','body_mismatch','上限ちょうどはサイズ検証を通過');
 p:=jsonb_set(p,'{body,padding}',to_jsonb((p->'body'->>'padding')||'a'));
 return next throws_ok(format('select public.street_api(''command_execute'',%L)',p),'PT422','invalid_input','上限1バイト超過');
end $$;
select * from pg_temp.size_test();
select * from finish();
rollback;
