-- P-17: 変更の記録と配信を分け、業務操作から送信障害を切り離す。
create or replace function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000,"command_lifetime_seconds":600,"command_rate_window_seconds":60,"command_rate_limit":120,"name_min":1,"name_max":10,"image_min_bytes":1,"image_max_bytes":2097152,"icon_upload_seconds":86400,"invite_days":7,"invite_weekly_limit":10,"invite_policy_max":1000,"operator_reason_min":1,"operator_reason_max":500,"sticker_name_min":1,"sticker_name_max":30,"sticker_id_length":16,"area_min_stickers":3,"area_min_square_meters":1,"attempt_seconds":120,"attempt_rate_seconds":60,"attempt_rate_limit":10,"visit_seconds":10800,"level_seconds":1800,"arrival_suppression_seconds":600,"observation_past_seconds":120,"observation_future_seconds":5,"presence_radius_m":20,"presence_cache_seconds":5,"presence_seconds":600,"presence_grid_m":10,"presence_grid_tolerance_m":0.001,"pin_body_min":1,"pin_body_max":500,"pin_durations_min":[15,30,60,180,360,720,1440],"pin_daily_limit":4,"pin_active_limit":2,"pin_recruit_limit":1,"pin_capacity_min":1,"pin_capacity_max":100,"notification_days":7,"message_hours":72,"chat_body_min":1,"chat_body_max":500,"chat_short_seconds":10,"chat_short_limit":5,"chat_long_seconds":60,"chat_long_limit":20,"mention_limit":5,"mention_interval_seconds":300,"chat_page_size":50,"chat_levels_limit":100,"member_search_limit":20,"report_description_max":1000,"report_rate_seconds":60,"report_rate_limit":10,"operator_page_size":100,"policy_version_min":1,"policy_version_max":100,"cleanup_hours":24,"unregistered_days":30,"push_history_days":7,"report_closed_days":30,"report_max_days":180,"operator_history_days":90,"counter_days":7,"withdraw_ticket_seconds":600,"withdraw_retry_seconds":300,"push_retry_seconds":[60,300,1800],"apns_refresh_seconds":2400,"worker_timeout_ms":10000,"key_years":1,"key_overlap_days":7,"review_offsets_m":[5,-5,80],"review_pin_offset_m":-30,"review_refresh_seconds":3600,"review_pin_capacity":6,"review_pin_hours":24,"signal_seconds":2}'::jsonb;
$$;
-- 追記だけにして、別の操作が宛先を逆順に変更してもロックが循環しない。
create table private.signal_events (
 id bigint generated always as identity primary key,
 topic text not null, what text not null check(what in ('pin','chat','notification','visibility','account'))
);
create table private.signal_pending (
 topic text not null, what text not null, dirty boolean not null default true,
 last_sent_at timestamptz, primary key(topic,what)
);
create table private.signal_expirations (
 source text not null, id uuid not null, topic text not null, what text not null,
 due_at timestamptz not null, primary key(source,id)
);
create index signal_expirations_due on private.signal_expirations(due_at);
create table private.signal_accounts (
 id uuid primary key, answer jsonb not null
);
insert into private.signal_accounts select id,private.account_access(id) from auth.users;

do $$ declare t text; begin
 foreach t in array array['signal_events','signal_pending','signal_expirations','signal_accounts'] loop
  execute pg_catalog.format('alter table private.%I enable row level security',t);
  execute pg_catalog.format('revoke all on private.%I from public,anon,authenticated',t);
 end loop;
end $$;

create function private.signal_changed(topic text, what text) returns void
language sql security definer set search_path='' as $$
 insert into private.signal_events(topic,what) values($1,$2);
$$;

-- 元の操作・運営・退会・清掃のどの経路も、変更と同じトランザクションで記録する。
create function private.signal_change() returns trigger
language plpgsql security definer set search_path='' as $$
declare r jsonb:=case when tg_op='DELETE' then pg_catalog.to_jsonb(old) else pg_catalog.to_jsonb(new) end;
 prior jsonb:=case when tg_op='INSERT' then null else pg_catalog.to_jsonb(old) end;
 target uuid; topic text; what text; due timestamptz; person record;
begin
 if tg_op='UPDATE' and r=prior then return null; end if;
 if tg_table_name in ('pins','messages','visits','notifications','restrictions') then
  delete from private.signal_expirations where source=tg_table_name and id=(r->>'id')::uuid;
 end if;
 if tg_table_name in ('pins','messages') then
  topic:='street:'||(r->>'street_id'); what:=case when tg_table_name='pins' then 'pin' else 'chat' end;
  perform private.signal_changed(topic,what);
  if tg_op<>'DELETE' and r->>'deleted_at' is null then
   due:=case when tg_table_name='pins' then (r->>'expires_at')::timestamptz
    else (r->>'created_at')::timestamptz+pg_catalog.make_interval(hours=>(private.constants()->>'message_hours')::int) end;
  end if;
 elsif tg_table_name='attendances' then
  select street_id into target from private.pins where id=(r->>'pin_id')::uuid;
  if target is not null then perform private.signal_changed('street:'||target::text,'pin'); end if;
 elsif tg_table_name='visits' then
  topic:='street:'||(r->>'street_id'); what:='chat';
  if tg_op<>'UPDATE' or r->'state' is distinct from prior->'state' or r->'ghost' is distinct from prior->'ghost' then
   perform private.signal_changed(topic,what);
  end if;
  if tg_op<>'DELETE' and r->>'state'='active' then due:=(r->>'expires_at')::timestamptz; end if;
 elsif tg_table_name='notifications' then
  topic:='user:'||(r->>'recipient_id'); what:='notification';
  if tg_op<>'UPDATE' or r->'acknowledged_at' is distinct from prior->'acknowledged_at' then
   perform private.signal_changed(topic,what);
  end if;
  if tg_op<>'DELETE' and r->>'acknowledged_at' is null then
   due:=(r->>'created_at')::timestamptz+pg_catalog.make_interval(days=>(private.constants()->>'notification_days')::int);
  end if;
 elsif tg_table_name='blocks' then
  perform private.signal_changed('user:'||(r->>'blocker_id'),'visibility');
  perform private.signal_changed('user:'||(r->>'blocked_id'),'visibility');
 elsif tg_table_name='policy' then
  if tg_op<>'UPDATE' or r->'version' is distinct from prior->'version' then
   for person in select id from auth.users loop perform private.signal_changed('user:'||person.id::text,'account'); end loop;
  end if;
 else
  target:=case when tg_table_name='street_icons' then (r->>'owner_id')::uuid else (r->>'id')::uuid end;
  -- 気配・人数・mode_version など、account_access に関係しない更新は対象外。
  if tg_table_name<>'members' or tg_op<>'UPDATE'
   or (r->'suspended_at',r->'withdrawn_at',r->'operator',r->'review')
      is distinct from (prior->'suspended_at',prior->'withdrawn_at',prior->'operator',prior->'review') then
   perform private.signal_changed('user:'||target::text,'account');
  end if;
  if tg_table_name='restrictions' and tg_op<>'DELETE' then
   topic:='user:'||target::text; what:='account'; due:=(r->>'until_at')::timestamptz;
  end if;
 end if;
 if due is not null then
  insert into private.signal_expirations values(tg_table_name,(r->>'id')::uuid,topic,what,due);
 end if;
 return null;
end $$;

do $$ declare t text; begin
 foreach t in array array['pins','messages','attendances','visits','notifications','blocks','members','profiles','street_icons','consents','restrictions','policy'] loop
  execute pg_catalog.format('create trigger signal_changed after insert or update or delete on private.%I for each row execute function private.signal_change()',t);
 end loop;
end $$;

-- 既存データも期限を迎えたら合図を送る。本文は記録しない。
insert into private.signal_expirations
 select 'pins',id,'street:'||street_id::text,'pin',expires_at from private.pins where deleted_at is null
 union all select 'messages',id,'street:'||street_id::text,'chat',created_at+pg_catalog.make_interval(hours=>(private.constants()->>'message_hours')::int) from private.messages where deleted_at is null
 union all select 'visits',id,'street:'||street_id::text,'chat',expires_at from private.visits where state='active'
 union all select 'notifications',id,'user:'||recipient_id::text,'notification',created_at+pg_catalog.make_interval(days=>(private.constants()->>'notification_days')::int) from private.notifications where acknowledged_at is null
 union all select 'restrictions',id,'user:'||id::text,'account',until_at from private.restrictions;

create function private.signal_flush() returns void
language plpgsql security definer set search_path='' as $$
declare r record; answer jsonb; previous jsonb; person uuid;
 gap interval:=pg_catalog.make_interval(secs=>(private.constants()->>'signal_seconds')::int);
begin
 if not pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('private.signal_flush',0)) then return; end if;
 -- 業務の行をロックしない。送信処理が業務操作のロックを待つこともない。
 with expired as (delete from private.signal_expirations where due_at<=pg_catalog.clock_timestamp() returning topic,what)
 insert into private.signal_events(topic,what) select topic,what from expired;
 for r in with consumed as (delete from private.signal_events returning topic,what)
  select distinct topic,what from consumed order by topic,what loop
  if r.what='account' then
   person:=pg_catalog.substr(r.topic,6)::uuid;
   if not exists(select 1 from auth.users where id=person) then continue; end if;
   answer:=private.account_access(person);
   select a.answer into previous from private.signal_accounts a where id=person;
   insert into private.signal_accounts values(person,answer) on conflict(id) do update set answer=excluded.answer;
   if answer is not distinct from previous then continue; end if;
  end if;
  insert into private.signal_pending(topic,what) values(r.topic,r.what)
   on conflict(topic,what) do update set dirty=true;
 end loop;
 for r in select * from private.signal_pending where dirty
  and (last_sent_at is null or last_sent_at<=pg_catalog.clock_timestamp()-gap) order by topic,what loop
  begin
   perform realtime.send(pg_catalog.jsonb_build_object('type','changed','what',r.what),'changed',r.topic,true);
  exception when others then null;
  end;
  -- 失敗も1回として扱う。合図に再送保証はない。
  update private.signal_pending set dirty=false,last_sent_at=pg_catalog.clock_timestamp() where topic=r.topic and what=r.what;
 end loop;
 delete from private.signal_accounts a where not exists(select 1 from auth.users u where u.id=a.id);
 delete from private.signal_pending where not dirty and last_sent_at<=pg_catalog.clock_timestamp()-gap;
end $$;

create function private.signal_authorized(topic text) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from private.members m where m.id=(select auth.uid()) and (
  $1='user:'||m.id::text
  or (private.account_access(m.id)->>'status'='active' and exists(
   select 1 from private.streets s where $1='street:'||s.id::text and private.visible_domain(m.id,s.id)))
 ));
$$;
revoke all on function private.signal_changed(text,text),private.signal_change(),private.signal_flush(),private.signal_authorized(text) from public,anon,authenticated;
-- policy 用の読み取り関数だけを許可する。private の業務操作は引き続き許可しない。
-- Storage の policy と同じく、スキーマの USAGE は与えない。
grant execute on function private.signal_authorized(text) to authenticated;
create policy signal_receive on realtime.messages for select to authenticated
 using(extension='broadcast' and private.signal_authorized((select realtime.topic())));
select cron.schedule('p17-signals',(private.constants()->>'signal_seconds')||' seconds','select private.signal_flush();');
