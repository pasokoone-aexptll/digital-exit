begin;
-- ローカルの一覧に依存せず、テスト終了時に元に戻す。
delete from private.filter_words;
select no_plan();
insert into auth.users(id) select ('35000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid from generate_series(1,5) n;
insert into auth.sessions(id,user_id) select id,id from auth.users where id::text like '35000000%';
insert into private.members(id) select id from auth.users where id::text like '35000000%' and right(id::text,1) in ('1','2','3');
insert into private.consents select id,'18_plus',false,(select version from private.policy),now() from auth.users where id::text like '35000000%' and right(id::text,1)<>'5';
insert into private.profiles(id,name,name_normalized,avatar_path,avatar_version)
 select id,'招待試験'||right(id::text,1),'招待試験'||right(id::text,1),id||'/avatar.jpg',now() from private.members where id::text like '35000000%';
insert into private.street_icons(owner_id,street_id,path,published)
 select m.id,s.id,m.id||'/icon.jpg',true from private.members m cross join private.streets s where m.id::text like '35000000%' and not s.review;
create function pg_temp.login(n int default 1) returns void language sql as $$
 select set_config('request.jwt.claims',jsonb_build_object('sub','35000000-0000-0000-0000-'||lpad(n::text,12,'0'),'session_id','35000000-0000-0000-0000-'||lpad(n::text,12,'0'),'role','authenticated')::text,true);
$$;
create function pg_temp.api(op text,p jsonb default '{}') returns jsonb language sql as $$ select public.street_api(op,p)-'server_time'; $$;
update private.members set operator=true where right(id::text,1)='1' and id::text like '35000000%';
select pg_temp.login();
create temp table r(label text primary key,command_id uuid,body jsonb,result jsonb);
create function pg_temp.issue(label text, place jsonb default '{"lat":36,"lon":139.8333333}') returns jsonb language plpgsql as $$
declare cmd uuid; body jsonb; result jsonb; begin
 cmd:=(pg_temp.api('command_prepare','{"kind":"sticker_create"}')->>'id')::uuid;
 body:=jsonb_build_object('name',replace(label,'_','-'),'place',place);
 result:=pg_temp.api('command_execute',jsonb_build_object('id',cmd,'body',body));
 insert into r values(label,cmd,body,result); return result;
end $$;
create function pg_temp.p(label text) returns jsonb language sql as $$ select jsonb_build_object('id',result->'id') from r where r.label=$1; $$;
create function pg_temp.ids(labels text[]) returns jsonb language sql as $$ select jsonb_build_object('ids',jsonb_agg(result->'id' order by label)) from r where label=any(labels); $$;
create function pg_temp.install(label text) returns void language plpgsql as $$ begin
 perform pg_temp.api('op_sticker_step',pg_temp.p(label)||'{"step":"verified_locked"}');
 perform pg_temp.api('op_sticker_step',pg_temp.p(label)||'{"step":"installed"}');
end $$;

select pg_temp.issue('A','{"lat":36,"lon":139.8333333}');
select pg_temp.issue('B','{"lat":36,"lon":139.8345}');
select pg_temp.issue('C','{"lat":36.001,"lon":139.8333333}');
select pg_temp.issue('D','{"lat":36.001,"lon":139.8345}');
select pg_temp.install(label) from r;
select pg_temp.api('op_area_publish',pg_temp.ids(array['A','B','C','D']));
create temp table original_street as select * from private.streets where not review;
select pg_temp.login(2);
create temp table entered as select pg_temp.api('checkin_prepare',jsonb_build_object('sticker_id',(select result->'sticker_id' from r where label='A'))) value;
select pg_temp.api('checkin_commit',jsonb_build_object('attempt_id',(select value->'attempt_id' from entered)));
create temp table original_visit as select * from private.visits where person_id=auth.uid();
select pg_temp.login(3);
create temp table pending as select pg_temp.api('checkin_prepare',jsonb_build_object('sticker_id',(select result->'sticker_id' from r where label='A'))) value;
select throws_ok(format('select pg_temp.api(''op_sticker_delete'',%L)',pg_temp.p('A')),'PT403','operator_required','運営以外は削除不可');
select pg_temp.login();
select is(pg_temp.api('op_sticker_delete',pg_temp.p('A')),'{"deleted":true}'::jsonb,'§10-12-2 公開中を削除');
select is((select to_jsonb(s) from private.streets s where not review),(select to_jsonb(s) from original_street s),'§10-12-2 公開済みの範囲と版は不変');
select is((select to_jsonb(v) from private.visits v where id=(select id from original_visit)),(select to_jsonb(v) from original_visit v),'参照している滞在は残る');
select is((select published_place from private.stickers where id=(pg_temp.p('A')->>'id')::uuid),(select place from private.stickers where id=(pg_temp.p('A')->>'id')::uuid),'公開時の場所を次の公開まで保持');
select pg_temp.login(3);
select throws_ok(format('select pg_temp.api(''checkin_commit'',%L)',jsonb_build_object('attempt_id',(select value->'attempt_id' from pending))),'PT409','inactive_sticker','削除前に用意した試みも入街不可');
select pg_temp.login();
select pg_temp.issue('registered');
update private.stickers set state='registered' where id=(pg_temp.p('registered')->>'id')::uuid;
select is(pg_temp.api('op_sticker_delete',pg_temp.p('registered')),'{"deleted":true}'::jsonb,'§10-12-2 registered から削除');
select pg_temp.issue('verified_locked');
update private.stickers set state='verified_locked' where id=(pg_temp.p('verified_locked')->>'id')::uuid;
select is(pg_temp.api('op_sticker_delete',pg_temp.p('verified_locked')),'{"deleted":true}'::jsonb,'§10-12-2 verified_locked から削除');
select pg_temp.issue('installed');
update private.stickers set state='installed' where id=(pg_temp.p('installed')->>'id')::uuid;
select is(pg_temp.api('op_sticker_delete',pg_temp.p('installed')),'{"deleted":true}'::jsonb,'§10-12-2 installed から削除');
select pg_temp.issue('published');
update private.stickers set state='published' where id=(pg_temp.p('published')->>'id')::uuid;
select is(pg_temp.api('op_sticker_delete',pg_temp.p('published')),'{"deleted":true}'::jsonb,'§10-12-2 published から削除');
select pg_temp.issue('suspended');
update private.stickers set state='suspended' where id=(pg_temp.p('suspended')->>'id')::uuid;
select is(pg_temp.api('op_sticker_delete',pg_temp.p('suspended')),'{"deleted":true}'::jsonb,'§10-12-2 suspended から削除');
select pg_temp.issue('replaced');
update private.stickers set state='replaced' where id=(pg_temp.p('replaced')->>'id')::uuid;
select is(pg_temp.api('op_sticker_delete',pg_temp.p('replaced')),'{"deleted":true}'::jsonb,'§10-12-2 replaced から削除');

select is(pg_temp.api('op_sticker_delete',pg_temp.p(label)),'{"deleted":true}'::jsonb,'§10-12-2 再削除は同じ答え '||label) from r where label not in ('B','C','D');
select is((select count(*) from private.operator_log l where l.target_id=(r.result->>'id')::uuid and operation='op_sticker_delete'),1::bigint,'§10-12-2 再送しても記録1行 '||label) from r where label not in ('B','C','D');
select ok(not exists(select 1 from jsonb_array_elements(pg_temp.api('op_stickers')->'stickers') v where v->'id'=r.result->'id'),'§10-12-2 一覧から除外 '||label) from r where label not in ('B','C','D');
select is((select state from private.stickers where id=(r.result->>'id')::uuid),'deleted','行と固有IDを保持 '||label) from r where label not in ('B','C','D');
select throws_ok(format('select pg_temp.api(''checkin_prepare'',%L)',jsonb_build_object('sticker_id',result->'sticker_id')),'PT409','inactive_sticker','§10-12-2 削除後は入街不可 '||label) from r where label not in ('B','C','D');
select throws_ok(format('select pg_temp.api(%L,%L)',op,pg_temp.p(label)||extra),'PT404','not_found','§10-12-2 削除対象への '||op||' '||label)
 from r cross join (values ('op_sticker_step','{"step":"verified_locked"}'::jsonb),('op_sticker_move','{"place":{"lat":36,"lon":139.8}}'::jsonb),('op_sticker_replace','{}'::jsonb),('op_sticker_suspend','{}'::jsonb)) operations(op,extra) where label not in ('B','C','D');
select throws_ok(format('select pg_temp.api(%L,%L)',op,pg_temp.ids(array['A','B','C'])),'PT404','not_found','削除済みを範囲の対象にできない '||op) from unnest(array['op_area_preview','op_area_publish']) op;
select is(pg_temp.api('op_area_publish',pg_temp.ids(array['B','C','D']))->'area_version',to_jsonb((select area_version+1 from original_street)),'次の公開で版が進む');
select ok((select published_place is null from private.stickers where id=(pg_temp.p('A')->>'id')::uuid),'次の公開で削除済みの公開位置も外す');
select is((select state from private.stickers where id=(pg_temp.p('A')->>'id')::uuid),'deleted','公開しても削除状態は戻らない');
select throws_ok($$select pg_temp.api('op_sticker_delete','{"id":"00000000-0000-0000-0000-000000000000"}')$$,'PT404','not_found','存在しない対象');
select throws_ok($$select pg_temp.api('op_sticker_delete','{"id":"invalid"}')$$,'PT422','invalid_input','IDの形式');
select throws_ok($$select pg_temp.api('op_sticker_delete','{}')$$,'PT422','invalid_input','IDは必須');
select * from finish();
rollback;
