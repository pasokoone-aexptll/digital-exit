begin;
-- ローカルの一覧に依存せず、テスト終了時に元に戻す。
delete from private.filter_words;
select no_plan();
create function pg_temp.invite_payload() returns jsonb language sql as $$
 select jsonb_build_object('code',repeat('A',(private.constants()->>'invite_length')::int));
$$;
insert into auth.users(id) values ('04000000-0000-0000-0000-000000000001');
insert into auth.sessions(id,user_id) values ('04000000-0000-0000-0000-000000000002','04000000-0000-0000-0000-000000000001');
select set_config('request.jwt.claims','{"sub":"04000000-0000-0000-0000-000000000001","session_id":"04000000-0000-0000-0000-000000000002","role":"authenticated"}',true);
insert into private.policy values(true,'local-dev','https://hello.dreamcloud.sh/terms/','https://hello.dreamcloud.sh/privacy/') on conflict(singleton) do nothing;
select is((public.street_api('account_access','{}')->>'status'),'unregistered','§2-1 未登録');
select throws_ok($$select public.street_api('invite_accept',pg_temp.invite_payload())$$,'PT403','membership_required','§2-3 同意前の招待');
select throws_ok($$select public.street_api('consent_accept','{"age_band":"13_17","guardian_declared":false,"policy_version":"local-dev","terms_accepted":true}')$$,'PT422','invalid_input','§2-9 保護者なし');
select throws_ok($$select public.street_api('consent_accept','{"age_band":"under13","guardian_declared":true,"policy_version":"local-dev","terms_accepted":true}')$$,'PT422','invalid_input','13歳未満の区分なし');
select throws_ok($$select public.street_api('consent_accept','{"age_band":"18_plus","guardian_declared":false,"policy_version":"old","terms_accepted":true}')$$,'PT409','version_conflict','版の不一致');
select lives_ok($$select public.street_api('consent_accept','{"age_band":"13_17","guardian_declared":true,"policy_version":"local-dev","terms_accepted":true}')$$,'未登録の同意');
select is(public.street_api('account_access','{}')->'consented','true'::jsonb,'§2-12 未登録の同意済み');
select lives_ok($$select public.street_api('consent_accept','{"age_band":"18_plus","guardian_declared":false,"policy_version":"local-dev","terms_accepted":true}')$$,'同じ版の再送');
select is((select age_band from private.consents where id='04000000-0000-0000-0000-000000000001'),'13_17','同じ版の申告を保持');
select throws_ok($$select public.street_api('invite_accept',pg_temp.invite_payload())$$,'PT422','invalid_input','招待の中身は P-07');

insert into private.members(id) values ('04000000-0000-0000-0000-000000000001');
select is(public.street_api('account_access','{}')->'missing','["name","avatar","street_icon"]'::jsonb,'missing の順番');
select is(public.street_api('account_access','{}')->>'status','setup_required','初期設定途中');
select lives_ok($$select public.street_api('invite_accept',pg_temp.invite_payload())$$,'会員の招待再送');
select throws_ok($$select public.street_api('consent_decline','{}')$$,'PT403','membership_required','会員は辞退できない');
insert into private.profiles(id,name,avatar_path,avatar_version) values ('04000000-0000-0000-0000-000000000001','test','test/avatar.jpg',now());
insert into private.street_icons(owner_id,street_id,path,published)
select '04000000-0000-0000-0000-000000000001',id,'test/icon.jpg',true from private.streets where not review;
select is(public.street_api('account_access','{}')->>'status','active','設定がそろうと利用中');
insert into private.restrictions values('04000000-0000-0000-0000-000000000001',now()+interval '1 day');
select ok(public.street_api('account_access','{}')->>'restricted_until' is not null,'投稿制限を返す');
update private.policy set version='next';
select is(public.street_api('account_access','{}')->>'status','consent_required','§2-11 版変更で同意待ち');
select lives_ok($$select public.street_api('consent_accept','{"age_band":"18_plus","guardian_declared":false,"policy_version":"next","terms_accepted":true}')$$,'再同意');
select is(public.street_api('account_access','{}')->>'status','active','§2-16 利用中に戻る');
select ok(public.street_api('account_access','{}')->>'restricted_until' is not null,'§2-16 制限も残る');
update private.profiles set name=null;
update private.policy set version='third';
select lives_ok($$select public.street_api('consent_accept','{"age_band":"18_plus","guardian_declared":false,"policy_version":"third","terms_accepted":true}')$$,'初期設定途中の再同意');
select is(public.street_api('account_access','{}')->'missing','["name"]'::jsonb,'§2-16 足りないものが戻る');
update private.profiles set avatar_hidden=true;
update private.street_icons set hidden=true,published=false where owner_id='04000000-0000-0000-0000-000000000001';
select is(public.street_api('account_access','{}')->'hidden_images','["avatar","street_icon"]'::jsonb,'非公開画像');
update private.restrictions set until_at=now();
select is(public.street_api('account_access','{}')->'restricted_until','null'::jsonb,'制限終了の境界');

create function pg_temp.check_inactive() returns setof text language plpgsql as $$
declare state text; op text; begin
 foreach state in array array['suspended','withdrawn'] loop
  update private.members set suspended_at=now(), withdrawn_at=case when state='withdrawn' then now() else null end where id='04000000-0000-0000-0000-000000000001';
  return next is(public.street_api('account_access','{}')->>'status',state,'状態の優先順 '||state);
  foreach op in array array['time','account_access','policy_get'] loop
   return next lives_ok(format('select public.street_api(%L,''{}'')',op),state||' の '||op);
  end loop;
  foreach op in array array['consent_accept','consent_decline','invite_accept'] loop
   return next throws_ok(format('select public.street_api(%L,''{}'')',op),'PT403','membership_required',state||' の拒否 '||op);
  end loop;
 end loop;
end $$;
select * from pg_temp.check_inactive();
update private.members set suspended_at=null,withdrawn_at=null;

create function pg_temp.check_input() returns setof text language plpgsql as $$
declare op record; value jsonb; begin
 for op in select * from private.operations() where name not in ('consent_decline') and name not like 'command_%' loop
  foreach value in array array['null'::jsonb,'[]','1','true','"text"','{"unknown":true}'] loop
   return next throws_ok(format('select public.street_api(%L,%L)',op.name,value),'PT422','invalid_input',op.name||' 入力の形');
  end loop;
 end loop;
 for value in select jsonb_build_object('age_band','18_plus','guardian_declared',false,'policy_version','third','terms_accepted',true) - k from unnest(array['age_band','guardian_declared','policy_version','terms_accepted']) k loop
  return next throws_ok(format('select public.street_api(''consent_accept'',%L)',value),'PT422','invalid_input','必須キー');
 end loop;
end $$;
-- 入力検証は利用中の会員で行い、会員の門で先に拒否されないようにする。
update private.profiles set name='test' where id=auth.uid();
update private.members set operator=true where id=auth.uid();
select * from pg_temp.check_input();
select throws_ok(format('select public.street_api(''time'',%L)',jsonb_build_object('x',repeat('a',(private.constants()->>'payload_bytes')::int))),'PT422','invalid_input','§1-8 バイト上限');
create function pg_temp.check_size_boundary() returns setof text language plpgsql as $$
declare p jsonb; v text; limit_bytes int := (private.constants()->>'payload_bytes')::int; begin
 p := '{"age_band":"18_plus","guardian_declared":false,"policy_version":"","terms_accepted":true}';
 v := repeat('a',limit_bytes-octet_length(p::text));
 update private.policy set version=v;
 p := jsonb_set(p,'{policy_version}',to_jsonb(v));
 return next is(octet_length(p::text),limit_bytes,'境界の payload バイト数');
 return next lives_ok(format('select public.street_api(''consent_accept'',%L)',p),'上限ちょうどは受け付ける');
 p := jsonb_set(p,'{policy_version}',to_jsonb(v||'a'));
 return next throws_ok(format('select public.street_api(''consent_accept'',%L)',p),'PT422','invalid_input','1バイト超過');
 update private.policy set version='third';
end $$;
select * from pg_temp.check_size_boundary();
select throws_ok($$select public.street_api('unknown','{}')$$,'PT422','invalid_input','未実装の操作');

-- 禁止語はテストのトランザクションだけに置く。
select is(private.content_blocked('Example'),false,'テスト用の空一覧では通る');
insert into private.filter_words(word) values ('Ａb c'),('かたかな');
select ok(private.content_blocked('prefix A-Ｂ　Ｃ suffix'),'NFKC・大小・空白・記号・部分一致');
select ok(private.content_blocked('ab★c'),'Unicode 記号');
select ok(private.content_blocked('ab。c'),'日本語句読点');
select ok(private.content_blocked(E'ab\tc'),'タブ');
select ok(not private.content_blocked('カタカナ'),'かなの種類は変えない');
select ok(not private.content_blocked('acb'),'順番は変えない');
select lives_ok(format('insert into private.filter_words(word) values(%L)',repeat('x',(private.constants()->>'filter_word_max')::int)),'禁止語の長さ上限');
select throws_ok(format('insert into private.filter_words(word) values(%L)',repeat('x',(private.constants()->>'filter_word_max')::int+1)),'23514',null,'禁止語の長さ上限外');
select throws_ok($$insert into private.filter_words(word) values('')$$,'23514',null,'禁止語は空にできない');

delete from private.filter_words;
select lives_ok(format('insert into private.filter_words(word) select ''word'' || n from generate_series(1,%s) n',private.constants()->>'filter_words_max'),'一覧の上限まで');
select throws_ok($$insert into private.filter_words(word) values('overflow')$$,'23514','invalid_input','一覧の上限超過');
select ok(private.content_blocked('prefixword1suffix'),'上限件数での照合');

select ok((select count(*)=2 and bool_and(area_lat_lon is null and area_xy is null and area_version is null) from private.streets),'初期の2街は範囲なし');
select ok((select count(*)=1 from vault.secrets where name='invite_key_1'),'Vault の世代1');
select ok((select length(decrypted_secret)=64 from vault.decrypted_secrets where name='invite_key_1'),'鍵は32バイトの hex（値は出さない）');

create function pg_temp.check_permissions() returns setof text language plpgsql as $$
declare t record; role_name text; action text; f record; begin
 for t in select c.oid,c.relname,c.relrowsecurity from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='private' and c.relkind='r' loop
  return next ok(t.relrowsecurity,t.relname||' RLS');
  foreach role_name in array array['anon','authenticated'] loop
   foreach action in array array['SELECT','INSERT','UPDATE','DELETE'] loop
    return next ok(not has_table_privilege(role_name,t.oid,action),role_name||' '||t.relname||' '||action||' 禁止');
   end loop;
  end loop;
 end loop;
 return next ok(not exists(select 1 from pg_policies where schemaname='private' and roles && array['anon','authenticated','public']::name[]),'アプリ用 policy なし');
 for f in select p.oid,p.proname,p.prosecdef,p.proconfig from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='private' or (n.nspname='public' and p.proname='street_api') loop
  return next ok(f.prosecdef and 'search_path=""'=any(f.proconfig),f.proname||' definer / search_path');
  if f.proname in ('image_writable','image_readable','report_image_readable','signal_authorized') then
   return next ok(has_function_privilege('authenticated',f.oid,'EXECUTE') and not has_schema_privilege('authenticated','private','USAGE') and not has_function_privilege('anon',f.oid,'EXECUTE'),f.proname||' Storage / Realtime policy だけで利用');
  elsif f.proname <> 'street_api' then
   return next ok(not has_function_privilege('authenticated',f.oid,'EXECUTE') and not has_function_privilege('anon',f.oid,'EXECUTE'),f.proname||' 内部関数');
  end if;
 end loop;
end $$;
select * from pg_temp.check_permissions();
select set_config('request.jwt.claims','{}',true);
select throws_ok(format('select public.street_api(%L,''{}'')',name),'PT401','unauthorized','未ログイン '||name) from private.operations();
select set_config('request.jwt.claims','{"sub":"04000000-0000-0000-0000-000000000001","session_id":"04000000-0000-0000-0000-000000000002"}',true);
update auth.sessions set not_after=now() where id='04000000-0000-0000-0000-000000000002';
select throws_ok($$select public.street_api('time','{}')$$,'PT401','unauthorized','セッション期限');
delete from auth.sessions where id='04000000-0000-0000-0000-000000000002';
select throws_ok($$select public.street_api('time','{}')$$,'PT401','unauthorized','セッション削除');
select * from finish();
rollback;
