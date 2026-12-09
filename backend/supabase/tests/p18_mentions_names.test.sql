begin;
select no_plan();
delete from private.filter_words;
create function pg_temp.uid(n int) returns uuid language sql as $$select ('18020000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid$$;
create function pg_temp.login(n int) returns void language sql as $$select set_config('request.jwt.claims',jsonb_build_object('sub',pg_temp.uid(n),'session_id',pg_temp.uid(n),'role','authenticated')::text,true)$$;
insert into auth.users(id) select pg_temp.uid(n) from generate_series(1,6) n;
insert into auth.sessions(id,user_id) select pg_temp.uid(n),pg_temp.uid(n) from generate_series(1,6) n;
insert into private.members(id,review) select pg_temp.uid(n),n>=5 from generate_series(1,6) n;
insert into private.consents select pg_temp.uid(n),'18_plus',false,(select version from private.policy),now() from generate_series(1,6) n;
insert into private.profiles(id,name,name_normalized,avatar_path) select pg_temp.uid(n),'回帰'||n,'回帰'||n,pg_temp.uid(n)||'/avatar.jpg' from generate_series(1,6) n;
insert into private.street_icons(owner_id,street_id,path,published,published_at) select m.id,s.id,m.id||'.jpg',true,now() from private.members m join private.streets s on m.review=s.review where m.id::text like '18020000%';
create temp table r(label text primary key,v jsonb);
select pg_temp.login(1);
insert into r values('command',public.street_api('command_prepare','{"kind":"chat_send"}'));
insert into r values('body',jsonb_build_object('body','@回帰2 @回帰3','mentions',jsonb_build_array(pg_temp.uid(2),pg_temp.uid(3))));
insert into r values('message',public.street_api('command_execute',jsonb_build_object('id',(select v->'id' from r where label='command'),'body',(select v from r where label='body'))));
-- 一覧（第三者）と受付の再取得・再実行（送信者）を実際の入口で確認する。
create function pg_temp.mention_check(expected_person jsonb,expected_name jsonb,label text) returns setof text language plpgsql as $$
declare actual jsonb; op text;
begin
 perform pg_temp.login(4);
 select x->'mentions'->0 into actual from jsonb_array_elements(public.street_api('chat_list','{}')->'messages') x where x->'id'=(select v->'id' from r where r.label='message');
 return next is(actual,jsonb_build_object('person',expected_person,'name_at_send',expected_name),label||' / chat_list');
 perform pg_temp.login(1);
 foreach op in array array['command_status','command_execute'] loop
  actual:=public.street_api(op,jsonb_build_object('id',(select v->'id' from r where r.label='command'))||case when op='command_execute' then jsonb_build_object('body',(select v from r where r.label='body')) else '{}'::jsonb end);
  if op='command_status' then actual:=actual->'result'; end if;
  return next is(actual->'mentions'->0,jsonb_build_object('person',expected_person,'name_at_send',expected_name),label||' / '||op);
 end loop;
end $$;
select * from pg_temp.mention_check(private.pin_person(pg_temp.uid(2)),to_jsonb('回帰2'::text),'見える人');
insert into private.blocks(blocker_id,blocked_id) values(pg_temp.uid(4),pg_temp.uid(2)),(pg_temp.uid(1),pg_temp.uid(2));
select * from pg_temp.mention_check(null,to_jsonb('回帰2'::text),'見る側からブロック');
delete from private.blocks where blocker_id in(pg_temp.uid(1),pg_temp.uid(4));
insert into private.blocks(blocker_id,blocked_id) values(pg_temp.uid(2),pg_temp.uid(4)),(pg_temp.uid(2),pg_temp.uid(1));
select * from pg_temp.mention_check(null,to_jsonb('回帰2'::text),'相手からブロック');
delete from private.blocks where blocker_id=pg_temp.uid(2);
update private.members set suspended_at=now() where id=pg_temp.uid(2);
select * from pg_temp.mention_check(null,to_jsonb('回帰2'::text),'利用停止');
update private.members set suspended_at=null,review=true where id=pg_temp.uid(2);
select * from pg_temp.mention_check(null,to_jsonb('回帰2'::text),'審査用の分離');
update private.members set review=false where id=pg_temp.uid(2);
-- 通報の保存対象は、退会者本人ではなく第三者が書いた投稿。
insert into private.reports(reporter_id,target_kind,target_id,target_owner_id,reason,description,evidence,message_id)
select pg_temp.uid(4),'message',(v->>'id')::uuid,pg_temp.uid(1),'other','',jsonb_build_object('message_id',v->'id'),(v->>'id')::uuid from r where label='message';
select pg_temp.login(2);
insert into r values('ticket',public.street_api('withdraw_prepare','{}'));
-- 後続処理が失敗すればメンションの消去も戻る。
create function pg_temp.stop_withdraw() returns trigger language plpgsql as $$begin raise exception 'rollback_probe'; end$$;
create trigger p18_stop_withdraw before update on private.profiles for each row execute function pg_temp.stop_withdraw();
select throws_ok($$select public.street_api('withdraw_confirm',jsonb_build_object('ticket',(select v->'ticket' from r where label='ticket')))$$,'PT503','request_failed','退会の途中失敗');
select is((select mentions->0->>'id' from private.messages where id=(select (v->>'id')::uuid from r where label='message')),pg_temp.uid(2)::text,'失敗時はメンションの消去も rollback');
drop trigger p18_stop_withdraw on private.profiles;
select lives_ok($$select public.street_api('withdraw_confirm',jsonb_build_object('ticket',(select v->'ticket' from r where label='ticket')))$$,'退会を確定');
select is((select mentions->0 from private.messages where id=(select (v->>'id')::uuid from r where label='message')),'{"id":null,"name_at_send":null}'::jsonb,'退会確定と同じまとまりで ID と名前を消す');
select is((select body from private.messages where id=(select (v->>'id')::uuid from r where label='message')),'@回帰2 @回帰3','本文の文字は保持');
select is((select mentions->1 from private.messages where id=(select (v->>'id')::uuid from r where label='message')),jsonb_build_object('id',pg_temp.uid(3),'name_at_send','回帰3'),'ほかの相手と順番は保持');
select is((select count(*)::int from private.reports where reporter_id=pg_temp.uid(4)),1,'第三者の通報は保持');
select * from pg_temp.mention_check(null,null,'退会直後');
select lives_ok($$select private.withdraw_data(pg_temp.uid(2))$$,'会員の行を削除');
select * from pg_temp.mention_check(null,null,'会員の行を削除した後');
-- 名前の正規化は既存処理、重複は本番・審査用の各領域だけ。
select pg_temp.login(1);
select lives_ok($$select public.street_api('profile_save','{"name":"Ｐ１８Ａ"}')$$,'本番の名前保存');
select pg_temp.login(5);
select lives_ok($$select public.street_api('profile_save','{"name":"p18a"}')$$,'別領域では正規化後の同名を使える');
select pg_temp.login(3);
select throws_ok($$select public.street_api('profile_save','{"name":"p18a"}')$$,'PT409','name_taken','本番内の重複は拒否');
select pg_temp.login(6);
select throws_ok($$select public.street_api('profile_save','{"name":"Ｐ１８Ａ"}')$$,'PT409','name_taken','審査用内の重複は拒否');
select lives_ok($$select public.street_api('profile_save','{"name":"p18b"}')$$,'同領域の別名は保存');
select throws_ok($$update private.profiles set name_normalized='p18a' where id=pg_temp.uid(6)$$,'23505',null,'直接書込みも一意制約で防ぐ');
select pg_temp.login(3);
select lives_ok($$select public.street_api('profile_save','{"name":"p18b"}')$$,'審査用で先に使った名前も本番で使える');
select throws_ok($$update private.members set review=false where id=pg_temp.uid(5)$$,'23505',null,'領域変更でも複合一意制約を守る');
select is((select review from private.members where id=pg_temp.uid(5)),true,'重複する領域変更は rollback');
select * from finish();
rollback;
