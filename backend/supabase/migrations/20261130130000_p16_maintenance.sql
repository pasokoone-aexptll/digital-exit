-- P-16: 定期処理・退会・Push 登録。
create or replace function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000,"command_lifetime_seconds":600,"command_rate_window_seconds":60,"command_rate_limit":120,"name_min":1,"name_max":10,"image_min_bytes":1,"image_max_bytes":2097152,"icon_upload_seconds":86400,"invite_days":7,"invite_weekly_limit":10,"invite_policy_max":1000,"operator_reason_min":1,"operator_reason_max":500,"sticker_name_min":1,"sticker_name_max":30,"sticker_id_length":16,"area_min_stickers":3,"area_min_square_meters":1,"attempt_seconds":120,"attempt_rate_seconds":60,"attempt_rate_limit":10,"visit_seconds":10800,"level_seconds":1800,"arrival_suppression_seconds":600,"observation_past_seconds":120,"observation_future_seconds":5,"presence_radius_m":20,"presence_cache_seconds":5,"presence_seconds":600,"presence_grid_m":10,"presence_grid_tolerance_m":0.001,"pin_body_min":1,"pin_body_max":500,"pin_durations_min":[15,30,60,180,360,720,1440],"pin_daily_limit":4,"pin_active_limit":2,"pin_recruit_limit":1,"pin_capacity_min":1,"pin_capacity_max":100,"notification_days":7,"message_hours":72,"chat_body_min":1,"chat_body_max":500,"chat_short_seconds":10,"chat_short_limit":5,"chat_long_seconds":60,"chat_long_limit":20,"mention_limit":5,"mention_interval_seconds":300,"chat_page_size":50,"chat_levels_limit":100,"member_search_limit":20,"report_description_max":1000,"report_rate_seconds":60,"report_rate_limit":10,"operator_page_size":100,"policy_version_min":1,"policy_version_max":100,"cleanup_hours":24,"unregistered_days":30,"push_history_days":7,"report_closed_days":30,"report_max_days":180,"operator_history_days":90,"counter_days":7,"withdraw_ticket_seconds":600,"withdraw_retry_seconds":300,"push_retry_seconds":[60,300,1800],"apns_refresh_seconds":2400,"worker_timeout_ms":10000,"key_years":1,"key_overlap_days":7,"review_offsets_m":[5,-5,80],"review_pin_offset_m":-30,"review_refresh_seconds":3600,"review_pin_capacity":6,"review_pin_hours":24}'::jsonb;
$$;
create or replace function private.operations() returns table(name text, audience text, blocked_when_inactive boolean, keys text[])
language sql immutable security definer set search_path = '' as $$
 values ('withdraw_prepare','login',false,array[]::text[]),('withdraw_confirm','login',false,array['ticket']),('push_registration','login',false,array['action','environment','token']),('op_members','operator',true,array['query','after']),
 ('op_member_suspend','operator',true,array['id','suspended','reason']),
 ('op_member_restrict','operator',true,array['id','until','reason']),
 ('op_invite_policy','operator',true,array['id','weekly_limit','paused','reason']),
 ('op_invites','operator',true,array['before']),
 ('op_invite_disable','operator',true,array['id','reason']),
 ('op_reports','operator',true,array['state','after']),
 ('op_report_get','operator',true,array['id']),
 ('op_report_resolve','operator',true,array['id','resolution','reason']),
 ('op_message_delete','operator',true,array['report_id','reason']),
 ('op_pin_delete','operator',true,array['report_id','reason']),
 ('op_image_hide','operator',true,array['report_id','reason']),
 ('op_filter_words','operator',true,array[]::text[]),
 ('op_filter_words_set','operator',true,array['add','remove','reason']),
 ('op_policy_raise','operator',true,array['version','reason']),
 ('profile_view','active',true,array['id']),('block_list','active',true,array[]::text[]),('block_set','active',true,array['id','blocked']),('report_create','active',true,array['target_kind','target_id','version','reason','description']),('chat_list','active',true,array['before']),('chat_levels','active',true,array['author_ids']),('chat_delete','active',true,array['id']),('member_search','active',true,array['query','for']),('notification_list','active',true,array[]::text[]),('notification_ack','active',true,array['id']),('pin_list','active',true,array[]::text[]),('pin_get','active',true,array['id']),('time','login',false,array[]::text[]),
 ('account_access','login',false,array[]::text[]),
 ('policy_get','login',false,array[]::text[]),
 ('consent_accept','login',true,array['age_band','guardian_declared','policy_version','terms_accepted']),
 ('consent_decline','login',true,array[]::text[]),
 ('invite_accept','login',true,array['code']),
 ('command_prepare','active',true,array['kind']),
 ('command_execute','active',true,array['id','body']),
 ('command_status','active',true,array['id']),
 ('command_cancel','active',true,array['id']),
 ('profile_get','setup',true,array[]::text[]),
 ('profile_save','setup',true,array['name']),
 ('profile_avatar_set','setup',true,array['path']),
 ('street_icon_get','setup',true,array[]::text[]),
 ('street_icon_prepare','setup',true,array[]::text[]),
 ('street_icon_publish','setup',true,array['id']),
 ('invite_list','active',true,array[]::text[]),
 ('invite_revoke','active',true,array['id']),
 ('street_get','active',true,array[]::text[]),
 ('op_stickers','operator',true,array[]::text[]),
 ('op_sticker_step','operator',true,array['id','step','reason']),
 ('op_sticker_move','operator',true,array['id','place','reason']),
 ('op_sticker_replace','operator',true,array['id','reason']),
 ('op_sticker_suspend','operator',true,array['id','reason']),
 ('op_area_preview','operator',true,array['ids']),
 ('op_area_publish','operator',true,array['ids','reason']),
 ('presence_get','active',true,array[]::text[]),
 ('checkin_prepare_review','active',true,array[]::text[]),
 ('visit_get','cleanup',false,array[]::text[]),
 ('checkin_prepare','active',true,array['sticker_id']),
 ('checkin_commit','active',true,array['attempt_id']),
 ('checkin_cancel','cleanup',false,array['attempt_id']),
 ('checkin_result','cleanup',false,array['attempt_id']),
 ('visit_observe','active',true,array['visit_id','seq','area_version','observed_at','accuracy_m','verdict','mode_version','point']),
 ('visit_end','cleanup',false,array['visit_id','reason']),
 ('presence_mode_set','active',true,array['ghost','request_id','mode_version','visit_id','seq','area_version','observed_at','accuracy_m','verdict','point']);
$$;
create or replace function public.street_api(operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid; sid uuid; claims jsonb; op record; access jsonb; result jsonb; current_policy private.policy;
begin
 -- JWT の検証は PostgREST。ここでは失効済み／削除済みのセッションも確認。
 claims := auth.jwt();
 begin
  uid := auth.uid(); sid := (claims->>'session_id')::uuid;
 exception when invalid_text_representation then perform private.fail('unauthorized'); end;
 if uid is null or sid is null or not exists(select 1 from auth.sessions s join auth.users u on u.id = s.user_id
  where s.id = sid and s.user_id = uid and (s.not_after is null or s.not_after > now()))
 then perform private.fail('unauthorized'); end if;
 select * into op from private.operations() where name = operation;
 if not found then perform private.fail('invalid_input'); end if;
 -- ブロックは両者の操作と直列化する。必ず UUID 順に Auth 行を取得し、PIN より先にロックする。
 -- 不正な入力はここでは解釈せず、従来どおり共通の門のあとで検査する。
 if operation in ('block_set','op_member_suspend','op_member_restrict','op_invite_policy') and pg_catalog.jsonb_typeof(payload->'id')='string'
  and payload->>'id' ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
  perform 1 from auth.users where id in (uid,(payload->>'id')::uuid) order by id for update;
 else
  perform 1 from auth.users where id=uid for update;
 end if;
 if exists(select 1 from private.withdrawals where person_id=uid) and not (operation='push_registration' and payload->>'action'='remove') then perform private.fail('membership_required'); end if;
 access := private.account_access(uid);
 if op.blocked_when_inactive and access->>'status' in ('suspended','withdrawn') then perform private.fail('membership_required'); end if;
 if op.audience = 'setup' and access->>'status' not in ('setup_required','active') then perform private.fail('membership_required'); end if;
 if op.audience = 'active' and access->>'status' <> 'active' then perform private.fail('membership_required'); end if;
 if op.audience = 'operator' then perform private.operator_require(uid); end if;
 if operation = 'invite_accept' and not (access->>'consented')::boolean then perform private.fail('membership_required'); end if;
 if operation = 'consent_decline' and access->>'status' <> 'unregistered' then perform private.fail('membership_required'); end if;
 if payload is null or jsonb_typeof(payload) <> 'object' or octet_length(payload::text) > (private.constants()->>'payload_bytes')::int
 then perform private.fail('invalid_input'); end if;
 if exists(select 1 from jsonb_object_keys(payload) k where not k = any(op.keys)) then perform private.fail('invalid_input'); end if;
 case operation
 when 'withdraw_prepare','withdraw_confirm' then result:=private.withdraw_dispatch(uid,operation,payload);
 when 'push_registration' then result:=private.push_register(uid,sid,payload);
 when 'op_members','op_member_suspend','op_member_restrict','op_invite_policy','op_invites','op_invite_disable','op_reports','op_report_get','op_report_resolve','op_message_delete','op_pin_delete','op_image_hide','op_filter_words','op_filter_words_set','op_policy_raise' then result := private.operator_dispatch(uid,operation,payload);
 when 'profile_view','block_list','block_set' then result := private.safety_dispatch(uid,operation,payload);
 when 'report_create' then result := private.report_create(uid,payload);
 when 'chat_list','chat_levels','chat_delete','member_search' then result := private.chat_dispatch(uid,operation,payload);
 when 'notification_list','notification_ack' then result := private.notification_dispatch(uid,operation,payload);
 when 'pin_list','pin_get' then result := private.pin_read(uid,operation,payload);
 when 'presence_get' then result := private.presence_get(uid);
 when 'visit_get','checkin_prepare_review','checkin_prepare','checkin_commit','checkin_cancel','checkin_result','visit_observe','visit_end','presence_mode_set' then result := private.visit_dispatch(uid,operation,payload);
 when 'street_get','op_stickers','op_sticker_step','op_sticker_move','op_sticker_replace','op_sticker_suspend','op_area_preview','op_area_publish' then result := private.street_dispatch(uid,operation,payload);
 when 'invite_list','invite_revoke' then result := private.invite_dispatch(uid,operation,payload);
 when 'profile_get','profile_save','profile_avatar_set','street_icon_get','street_icon_prepare','street_icon_publish' then
  result := private.profile_dispatch(uid,operation,payload);
 when 'command_prepare', 'command_execute', 'command_status', 'command_cancel' then
  result := private.command_dispatch(uid,operation,payload);
 when 'time' then result := '{}';
 when 'account_access' then result := access;
 when 'policy_get' then
  select * into strict current_policy from private.policy;
  result := jsonb_build_object('version',current_policy.version,'terms_url',current_policy.terms_url,'privacy_url',current_policy.privacy_url);
 when 'consent_accept' then
  if not (payload ?& op.keys) or jsonb_typeof(payload->'age_band') <> 'string'
   or payload->>'age_band' not in ('13_17','18_plus')
   or jsonb_typeof(payload->'guardian_declared') <> 'boolean'
   or (payload->>'age_band' = '13_17' and payload->'guardian_declared' <> 'true'::jsonb)
   or jsonb_typeof(payload->'policy_version') <> 'string' or payload->'terms_accepted' <> 'true'::jsonb
  then perform private.fail('invalid_input'); end if;
  select * into strict current_policy from private.policy for share;
  if payload->>'policy_version' <> current_policy.version then perform private.fail('version_conflict'); end if;
  insert into private.consents(id,age_band,guardian_declared,policy_version)
  values(uid,payload->>'age_band',(payload->>'guardian_declared')::boolean,current_policy.version)
  on conflict(id) do update set age_band=excluded.age_band, guardian_declared=excluded.guardian_declared,
   policy_version=excluded.policy_version, accepted_at=now()
  where private.consents.policy_version <> excluded.policy_version;
  result := '{"accepted":true}';
 when 'consent_decline' then
  delete from auth.users where id = uid;
  result := '{"deleted":true}';
 when 'invite_accept' then
  if not (payload ? 'code') or jsonb_typeof(payload->'code') <> 'string'
   or char_length(payload->>'code') <> (private.constants()->>'invite_length')::int
   or payload->>'code' !~ '^[0-9A-Z]+$' then perform private.fail('invalid_input'); end if;
  if access->>'status' = 'unregistered' then
   if not private.invite_validate(uid,payload->>'code') then perform private.fail('invalid_input'); end if;
   insert into private.members(id) values(uid);
  end if;
  result := '{"accepted":true}';
 end case;
 if operation='street_get' then
  result:=result || pg_catalog.jsonb_build_object('my_visit_count',coalesce((select count from private.visit_counts where person_id=uid and street_id=(result->>'id')::uuid),0));
 end if;
 return result || jsonb_build_object('server_time',private.utc(clock_timestamp()));
exception when sqlstate 'PT401' or sqlstate 'PT403' or sqlstate 'PT404' or sqlstate 'PT409' or sqlstate 'PT422' or sqlstate 'PT429' then raise;
 when others then
  -- 中身・個人情報は記録しない。
  raise log 'street_api request_failed SQLSTATE=%', sqlstate;
  perform private.fail('request_failed');
end $$;

create table private.push_devices (
 person_id uuid not null references auth.users(id) on delete cascade,
 session_id uuid primary key references auth.sessions(id) on delete cascade,
 environment text not null check(environment in ('development','production')),
 token text not null check(token ~ '^[0-9a-f]+$')
);
create index on private.push_devices(person_id);
create table private.withdraw_tickets (
 person_id uuid primary key references auth.users(id) on delete cascade,
 ticket uuid not null unique, expires_at timestamptz not null
);
-- Auth の削除が済むまで、会員行に依存せず再試行できる。
create table private.withdrawals (
 person_id uuid primary key, stage text not null check(stage in ('data','auth')),
 next_attempt_at timestamptz not null default pg_catalog.clock_timestamp()
);
create index on private.withdrawals(next_attempt_at);
alter table private.operator_log alter column operator_id drop not null;
alter table private.operator_log drop constraint operator_log_operator_id_fkey,
 add constraint operator_log_operator_id_fkey foreign key(operator_id) references private.members(id) on delete set null;
alter table private.members drop constraint members_latest_visit_id_fkey,
 add constraint members_latest_visit_id_fkey foreign key(latest_visit_id) references private.visits(id) on delete set null;
alter table private.checkin_attempts drop constraint checkin_attempts_visit_id_fkey,
 add constraint checkin_attempts_visit_id_fkey foreign key(visit_id) references private.visits(id) on delete set null;
alter table private.notifications drop constraint notifications_person_id_fkey,
 add constraint notifications_person_id_fkey foreign key(person_id) references private.members(id) on delete set null;
alter table private.notifications drop constraint notifications_pin_host_id_fkey,
 add constraint notifications_pin_host_id_fkey foreign key(pin_host_id) references private.members(id) on delete set null;
alter table private.attendances drop constraint attendances_pin_id_fkey,
 add constraint attendances_pin_id_fkey foreign key(pin_id) references private.pins(id) on delete cascade;

do $$ declare t text; begin
 foreach t in array array['push_devices','withdraw_tickets','withdrawals'] loop
  execute pg_catalog.format('alter table private.%I enable row level security',t);
  execute pg_catalog.format('revoke all on private.%I from public,anon,authenticated',t);
 end loop;
end $$;

create or replace function private.member_push_clear(person uuid) returns void
language sql security definer set search_path='' as $$
 delete from private.push_devices where person_id=person;
$$;
create function private.push_register(person uuid,session uuid,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 if payload->>'action'='remove' then
  if payload ?| array['token','environment'] then perform private.fail('invalid_input'); end if;
  delete from private.push_devices where person_id=person and session_id=session;
  return '{"registered":false}'::jsonb;
 end if;
 if payload->>'action' is distinct from 'register'
 or pg_catalog.jsonb_typeof(payload->'environment') is distinct from 'string'
 or payload->>'environment' not in ('development','production')
 or pg_catalog.jsonb_typeof(payload->'token') is distinct from 'string'
 or payload->>'token' !~ '^[0-9A-Fa-f]+$' then perform private.fail('invalid_input'); end if;
 if private.account_access(person)->>'status'<>'active' then perform private.fail('membership_required'); end if;
 insert into private.push_devices values(person,session,payload->>'environment',pg_catalog.lower(payload->>'token'))
 on conflict(session_id) do update set environment=excluded.environment,token=excluded.token
 where private.push_devices.person_id=person;
 return '{"registered":true}'::jsonb;
end $$;
create function public.push_registration(action text,environment text default null,token text default null) returns jsonb
language sql security definer set search_path='' as $$
 select public.street_api('push_registration',pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object('action',action,'environment',environment,'token',token)));
$$;
revoke all on function public.push_registration(text,text,text) from public,anon;
grant execute on function public.push_registration(text,text,text) to authenticated;

create function private.withdraw_dispatch(person uuid,operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare w private.withdraw_tickets; p private.pins; v uuid; t timestamptz:=pg_catalog.clock_timestamp();
begin
 if operation='withdraw_prepare' then
  insert into private.withdraw_tickets values(person,pg_catalog.gen_random_uuid(),t+pg_catalog.make_interval(secs=>(private.constants()->>'withdraw_ticket_seconds')::int))
  on conflict(person_id) do update set ticket=excluded.ticket,expires_at=excluded.expires_at returning * into w;
  return pg_catalog.jsonb_build_object('ticket',w.ticket,'expires_at',private.utc(w.expires_at));
 end if;
 select * into w from private.withdraw_tickets where person_id=person and ticket=private.input_uuid(payload,'ticket') for update;
 if not found then perform private.fail('not_found'); end if;
 if w.expires_at<=t then perform private.fail('attempt_expired'); end if;
 update private.members set withdrawn_at=coalesce(withdrawn_at,t) where id=person;
 for v in select id from private.visits where person_id=person and state='active' order by id for update loop
  perform private.visit_finish(v,'withdrawn');
 end loop;
 for p in select * from private.pins where host_id=person order by id for update loop
  if p.deleted_at is null then
   update private.pins set deleted_at=t,deleted_reason='withdrawn',version=version+1 where id=p.id;
   perform private.pin_clear(p.id,'pin_deleted');
  end if;
 end loop;
 delete from private.attendances where person_id=person;
 update private.messages set deleted_at=coalesce(deleted_at,t) where author_id=person;
 update private.profiles set name=null,name_normalized=null,avatar_hidden=true where id=person;
 update private.street_icons set published=false,hidden=true where owner_id=person;
 delete from private.blocks where blocker_id=person or blocked_id=person;
 delete from private.notifications where recipient_id=person;
 perform private.member_push_clear(person);
 delete from private.invitations where issuer_id=person;
 update private.invitations set recipient_id=null where recipient_id=person;
 delete from private.restrictions where id=person;
 delete from private.rate_counters where person_id=person;
 delete from private.pin_daily_counts where person_id=person;
 delete from private.mention_notices where sender_id=person or recipient_id=person;
 delete from private.commands where person_id=person;
 delete from private.reports where reporter_id=person or target_owner_id=person;
 update private.operator_log set operator_id=null where operator_id=person;
 -- target_id は街・PIN・通報も指す。人を対象にした操作だけを匿名化する。
 update private.operator_log set target_id=null where target_id=person
 and operation in ('op_member_suspend','op_member_restrict','op_invite_policy');
 insert into private.withdrawals(person_id,stage) values(person,'data') on conflict do nothing;
 delete from private.withdraw_tickets where person_id=person;
 return '{"withdrawn":true}'::jsonb;
end $$;

-- Storage API の成功後に実行。画像の削除と Auth の削除の間で再起動しても続けられる。
create function private.withdraw_data(person uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from private.withdrawals where person_id=person and stage='data') then return; end if;
 delete from private.reports where reporter_id=person or target_owner_id=person;
 delete from private.notifications where recipient_id=person;
 delete from private.attendances where person_id=person;
 delete from private.pins where host_id=person;
 delete from private.messages where author_id=person;
 delete from private.presence where person_id=person;
 delete from private.checkin_attempts where person_id=person;
 delete from private.visits where person_id=person;
 delete from private.presence_mode_requests where person_id=person;
 delete from private.visit_counts where person_id=person;
 delete from private.daily_icons where person_id=person;
 delete from private.street_icons where owner_id=person;
 delete from private.retired_avatars where owner_id=person;
 delete from private.profiles where id=person;
 delete from private.invite_policies where person_id=person;
 delete from private.invitations where issuer_id=person;
 update private.invitations set recipient_id=null where recipient_id=person;
 delete from private.blocks where blocker_id=person or blocked_id=person;
 delete from private.restrictions where id=person;
 delete from private.rate_counters where person_id=person;
 delete from private.pin_daily_counts where person_id=person;
 delete from private.mention_notices where sender_id=person or recipient_id=person;
 delete from private.commands where person_id=person;
 delete from private.push_devices where person_id=person;
 delete from private.consents where id=person;
 delete from private.withdraw_tickets where person_id=person;
 delete from private.members where id=person;
 update private.withdrawals set stage='auth' where person_id=person;
end $$;

create function private.cleanup() returns void
language plpgsql security definer set search_path='' as $$
declare t timestamptz:=pg_catalog.clock_timestamp(); c jsonb:=private.constants(); v record;
 grace interval:=pg_catalog.make_interval(hours=>(c->>'cleanup_hours')::int);
begin
 -- Auth → 滞在の順で通常操作と同じロックを取る。
 for v in select person_id,id from private.visits where state='active' and expires_at<=t order by person_id loop
  perform 1 from auth.users where id=v.person_id for update;
  if exists(select 1 from private.visits where id=v.id and state='active' and expires_at<=t) then
   perform private.visit_finish(v.id,'expired');
  end if;
 end loop;
 perform private.pin_expire();
 delete from private.presence where expires_at<=t;
 delete from private.reports where resolved_at<=t-pg_catalog.make_interval(days=>(c->>'report_closed_days')::int)
 or created_at<=t-pg_catalog.make_interval(days=>(c->>'report_max_days')::int);
 delete from private.messages m where least(m.deleted_at,m.created_at+pg_catalog.make_interval(hours=>(c->>'message_hours')::int))<=t-grace
 and not private.report_retains('message',m.id);
 delete from private.pins p where least(p.deleted_at,p.expires_at)<=t-grace and not private.report_retains('pin',p.id);
 delete from private.notifications n where not private.notification_active(n,t);
 delete from private.push_outbox where finished_at<=t-pg_catalog.make_interval(days=>(c->>'push_history_days')::int);
 delete from private.checkin_attempts where accept_until<=t-grace;
 delete from private.commands where accept_until<=t-grace;
 delete from private.visits where ended_at<=t-grace;
 delete from private.operator_log where created_at<=t-pg_catalog.make_interval(days=>(c->>'operator_history_days')::int);
 delete from private.rate_counters where created_at<=t-pg_catalog.make_interval(days=>(c->>'counter_days')::int);
 delete from private.pin_daily_counts where day<(t-pg_catalog.make_interval(days=>(c->>'counter_days')::int) at time zone 'Asia/Tokyo')::date;
 delete from private.mention_notices where notified_at<=t-pg_catalog.make_interval(days=>(c->>'counter_days')::int);
 delete from private.withdraw_tickets where expires_at<=t-grace;
 -- 会員化との競争は Auth ロック後に再検査。後始末中はログイン操作も拒む。
 for v in select id from auth.users where coalesce(last_sign_in_at,created_at)<=t-pg_catalog.make_interval(days=>(c->>'unregistered_days')::int) order by id for update loop
  if not exists(select 1 from private.members where id=v.id) then
   insert into private.withdrawals(person_id,stage) values(v.id,'data') on conflict do nothing;
  end if;
 end loop;
end $$;

create function private.cleanup_images() returns table(bucket text,path text)
language sql volatile security definer set search_path='' as $$
 select o.bucket_id,o.name from storage.objects o
 where o.bucket_id in ('avatars','street-icons')
 and not private.report_retains_image(o.bucket_id,o.name)
 and (
 exists(select 1 from private.withdrawals w where pg_catalog.split_part(o.name,'/',1)=w.person_id::text)
 or (o.bucket_id='avatars' and exists(select 1 from private.retired_avatars a where a.path=o.name
 and a.retired_at<=pg_catalog.clock_timestamp()-pg_catalog.make_interval(hours=>(private.constants()->>'cleanup_hours')::int)))
 or (o.bucket_id='street-icons' and exists(select 1 from private.street_icons i where i.path=o.name
 and i.retired_at<=pg_catalog.clock_timestamp()-pg_catalog.make_interval(hours=>(private.constants()->>'cleanup_hours')::int)))
 or (coalesce(o.updated_at,o.created_at)<=pg_catalog.clock_timestamp()-pg_catalog.make_interval(hours=>(private.constants()->>'cleanup_hours')::int)
 and not exists(select 1 from private.profiles p where o.bucket_id='avatars' and p.avatar_path=o.name)
 and not exists(select 1 from private.retired_avatars a where o.bucket_id='avatars' and a.path=o.name)
 and not exists(select 1 from private.street_icons i where o.bucket_id='street-icons' and i.path=o.name and (i.published_at is not null or i.retired_at is not null)))
 );
$$;
create function private.cleanup_image_done(bucket text,path text) returns void
language plpgsql security definer set search_path='' as $$
begin
 if bucket='avatars' then delete from private.retired_avatars a where a.path=cleanup_image_done.path;
 else delete from private.street_icons i where i.path=cleanup_image_done.path and i.published=false; end if;
end $$;

create table private.invite_key_retirement (
 secret_id uuid primary key references vault.secrets(id) on delete cascade, retired_at timestamptz not null
);
alter table private.invite_key_retirement enable row level security;
revoke all on private.invite_key_retirement from public,anon,authenticated;
create function private.rotate_invite_key() returns void
language plpgsql security definer set search_path='' as $$
declare current_key integer; old_key vault.secrets; t timestamptz:=pg_catalog.clock_timestamp();
begin
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('invite_key_rotation',0));
 current_key:=private.invite_current_key();
 select * into old_key from vault.secrets where name='invite_key_'||current_key::text;
 if current_key is null or old_key.created_at<=t-pg_catalog.make_interval(years=>(private.constants()->>'key_years')::int) then
  -- 世代の契約の範囲を超えたら秘密を置き換えず停止する。
  if current_key=255 then raise exception 'invite_key_generation_exhausted'; end if;
  perform vault.create_secret(pg_catalog.encode(extensions.gen_random_bytes(32),'hex'),'invite_key_'||coalesce(current_key+1,1)::text);
  if old_key.id is not null then insert into private.invite_key_retirement values(old_key.id,t) on conflict do nothing; end if;
 end if;
 delete from vault.secrets s using private.invite_key_retirement r where s.id=r.secret_id
 and r.retired_at<=t-pg_catalog.make_interval(days=>(private.constants()->>'key_overlap_days')::int);
end $$;

create extension if not exists pg_cron;
create extension if not exists pg_net with schema extensions;
create function private.invoke_maintenance(task text) returns bigint
language plpgsql security definer set search_path='' as $$
declare base text; secret text;
begin
 select decrypted_secret into base from vault.decrypted_secrets where name='maintenance_url';
 select decrypted_secret into secret from vault.decrypted_secrets where name='maintenance_secret';
 if base is null or secret is null then return null; end if;
 return net.http_post(url:=base,headers:=pg_catalog.jsonb_build_object('Content-Type','application/json','apikey',secret),
 body:=pg_catalog.jsonb_build_object('task',task),timeout_milliseconds:=(private.constants()->>'worker_timeout_ms')::int);
end $$;
create function private.push_wake() returns trigger
language plpgsql security definer set search_path='' as $$
begin perform private.invoke_maintenance('push'); return null; end $$;
create trigger push_wake after insert on private.push_outbox for each statement execute function private.push_wake();
select cron.schedule('p16-cleanup','* * * * *','select private.cleanup(); select private.invoke_maintenance(''cleanup'');');
select cron.schedule('p16-push','* * * * *','select private.invoke_maintenance(''push'');');
select cron.schedule('p16-withdrawals','* * * * *','select private.invoke_maintenance(''withdrawals'');');
select cron.schedule('p16-keys','0 0 * * *','select private.rotate_invite_key();');

create table private.review_samples (
 slot text primary key check(slot in ('aoi','ren','mio')), person_id uuid unique not null references private.members(id)
);
alter table private.review_samples enable row level security;
revoke all on private.review_samples from public,anon,authenticated;
create function private.review_refresh(content boolean) returns void
language plpgsql security definer set search_path='' as $$
declare s private.streets; r record; person uuid; v uuid; p uuid; center jsonb; point jsonb; ll jsonb;
 t timestamptz:=pg_catalog.clock_timestamp(); c jsonb:=private.constants(); dx numeric; grid numeric:=(c->>'presence_grid_m')::numeric;
begin
 select * into s from private.streets where review and area_xy is not null order by id limit 1 for update;
 if not found then return; end if;
 select pg_catalog.jsonb_build_object('x',avg((x->>'x')::numeric),'y',avg((x->>'y')::numeric)) into center from pg_catalog.jsonb_array_elements(s.area_xy) x;
 for r in select * from (values ('aoi','sample_aoi', (c->'review_offsets_m'->>0)::numeric),('ren','sample_ren',(c->'review_offsets_m'->>1)::numeric),('mio','sample_mio',(c->'review_offsets_m'->>2)::numeric)) q(slot,name,offset_m) loop
  select person_id into person from private.review_samples where slot=r.slot;
  if person is null then
   if not content then continue; end if;
   person:=pg_catalog.gen_random_uuid();
   insert into auth.users(id,created_at,updated_at) values(person,t,t);
   insert into private.members(id,review) values(person,true);
   insert into private.review_samples values(r.slot,person);
   insert into private.consents values(person,'18_plus',false,(select version from private.policy),t);
   insert into private.profiles(id,name,name_normalized,avatar_path,avatar_version) values(person,r.name,r.name,person||'/sample.jpg',t);
   insert into private.street_icons(owner_id,street_id,path,published,published_at) values(person,s.id,person||'/sample.jpg',true,t);
  end if;
  point:=pg_catalog.jsonb_build_object('x',pg_catalog.floor(((center->>'x')::numeric+r.offset_m)/grid)*grid+grid/2,'y',pg_catalog.floor((center->>'y')::numeric/grid)*grid+grid/2);
  -- 外なら決まった点へ寄せる。PIN の座標検査と同じ多角形を使う。
  ll:=private.presence_center(pg_catalog.jsonb_build_array(point),s.area_xy);
  if not exists(select 1 from pg_catalog.jsonb_array_elements(s.area_xy)) then return; end if;
  declare g extensions.geometry; vertices extensions.geometry[]; begin
   select pg_catalog.array_agg(extensions.st_makepoint((x->>'x')::float8,(x->>'y')::float8) order by n) into vertices from pg_catalog.jsonb_array_elements(s.area_xy) with ordinality a(x,n);
   g:=extensions.st_makepolygon(extensions.st_makeline(vertices||vertices[1]));
   if not extensions.st_covers(g,extensions.st_makepoint((point->>'x')::float8,(point->>'y')::float8)) then point:=center; end if;
  end;
  select id into v from private.visits where person_id=person and state='active';
  if v is null then
   insert into private.visits(person_id,street_id,writer_session,expires_at,ghost,mode_version)
   values(person,s.id,pg_catalog.gen_random_uuid(),t+pg_catalog.make_interval(secs=>(c->>'visit_seconds')::int),false,0) returning id into v;
   update private.members set latest_visit_id=v where id=person;
  else update private.visits set expires_at=t+pg_catalog.make_interval(secs=>(c->>'visit_seconds')::int) where id=v; end if;
  insert into private.presence values(person,v,point,t,t+pg_catalog.make_interval(secs=>(c->>'presence_seconds')::int))
  on conflict(person_id) do update set visit_id=excluded.visit_id,point=excluded.point,received_at=excluded.received_at,expires_at=excluded.expires_at;
  if content then
   update private.messages set deleted_at=coalesce(deleted_at,t) where author_id=person;
   delete from private.messages m where author_id=person and not private.report_retains('message',m.id);
   insert into private.messages(street_id,author_id,kind,body) values(s.id,person,'post',case r.slot when 'aoi' then 'こんばんは' when 'ren' then '公園のほう、人いますか？' else '3人くらいいます' end);
   if r.slot<>'ren' and not exists(select 1 from private.pins where host_id=person and deleted_at is null and expires_at>=t+pg_catalog.make_interval(secs=>(c->>'review_refresh_seconds')::int)) then
    delete from private.attendances where pin_id in(select id from private.pins where host_id=person);
    update private.pins set deleted_at=coalesce(deleted_at,t) where host_id=person;
    delete from private.pins p where host_id=person and not private.report_retains('pin',p.id);
    dx:=case when r.slot='mio' then (c->>'review_pin_offset_m')::numeric else 0 end;
    ll:=private.presence_center(pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('x',(center->>'x')::numeric+dx,'y',(center->>'y')::numeric)),s.area_xy);
    insert into private.pins(host_id,street_id,body,place,recruiting,capacity,expires_at)
    values(person,s.id,case r.slot when 'aoi' then '公園でボードゲームしてます。途中参加OK' else 'この辺り、今日は静か' end,ll,r.slot='aoi',case when r.slot='aoi' then (c->>'review_pin_capacity')::int end,t+pg_catalog.make_interval(hours=>(c->>'review_pin_hours')::int)) returning id into p;
    if r.slot='aoi' then
     -- ren は後のループで作られることがあるため、参加の追加は最後に行う。
     null;
    end if;
   end if;
  end if;
 end loop;
 if content then
  insert into private.attendances(pin_id,person_id,state)
  select p.id,r.person_id,'arrived' from private.pins p join private.review_samples a on a.person_id=p.host_id and a.slot='aoi'
  cross join private.review_samples r where r.slot='ren' and p.deleted_at is null and p.expires_at>t on conflict(pin_id,person_id) do nothing;
 end if;
end $$;
select cron.schedule('p16-review-content','0 * * * *','select private.invoke_maintenance(''review'');');
select cron.schedule('p16-review-presence','*/5 * * * *','select private.review_refresh(false);');

create table private.push_deliveries (
 outbox_id uuid not null references private.push_outbox(id) on delete cascade,
 session_id uuid not null references auth.sessions(id) on delete cascade,
 primary key(outbox_id,session_id)
);
alter table private.push_deliveries enable row level security;
revoke all on private.push_deliveries from public,anon,authenticated;
