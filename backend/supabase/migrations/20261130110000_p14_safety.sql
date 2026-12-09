-- P-14: プロフィール・ブロック・通報。
create or replace function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000,"command_lifetime_seconds":600,"command_rate_window_seconds":60,"command_rate_limit":120,"name_min":1,"name_max":10,"image_min_bytes":1,"image_max_bytes":2097152,"icon_upload_seconds":86400,"invite_days":7,"invite_weekly_limit":10,"invite_policy_max":1000,"operator_reason_min":1,"operator_reason_max":500,"sticker_name_min":1,"sticker_name_max":30,"sticker_id_length":16,"area_min_stickers":3,"area_min_square_meters":1,"attempt_seconds":120,"attempt_rate_seconds":60,"attempt_rate_limit":10,"visit_seconds":10800,"level_seconds":1800,"arrival_suppression_seconds":600,"observation_past_seconds":120,"observation_future_seconds":5,"presence_radius_m":20,"presence_cache_seconds":5,"presence_seconds":600,"presence_grid_m":10,"presence_grid_tolerance_m":0.001,"pin_body_min":1,"pin_body_max":500,"pin_durations_min":[15,30,60,180,360,720,1440],"pin_daily_limit":4,"pin_active_limit":2,"pin_recruit_limit":1,"pin_capacity_min":1,"pin_capacity_max":100,"notification_days":7,"message_hours":72,"chat_body_min":1,"chat_body_max":500,"chat_short_seconds":10,"chat_short_limit":5,"chat_long_seconds":60,"chat_long_limit":20,"mention_limit":5,"mention_interval_seconds":300,"chat_page_size":50,"chat_levels_limit":100,"member_search_limit":20,"report_description_max":1000,"report_rate_seconds":60,"report_rate_limit":10}'::jsonb;
$$;
create or replace function private.operations() returns table(name text, audience text, blocked_when_inactive boolean, keys text[])
language sql immutable security definer set search_path = '' as $$
 values ('profile_view','active',true,array['id']),('block_list','active',true,array[]::text[]),('block_set','active',true,array['id','blocked']),('report_create','active',true,array['target_kind','target_id','version','reason','description']),('chat_list','active',true,array['before']),('chat_levels','active',true,array['author_ids']),('chat_delete','active',true,array['id']),('member_search','active',true,array['query','for']),('notification_list','active',true,array[]::text[]),('notification_ack','active',true,array['id']),('pin_list','active',true,array[]::text[]),('pin_get','active',true,array['id']),('time','login',false,array[]::text[]),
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


create table private.reports (
 id uuid primary key default pg_catalog.gen_random_uuid(),
 reporter_id uuid not null references private.members(id),
 target_kind text not null check(target_kind in ('message','pin','avatar','street_icon')),
 target_id uuid not null,
 target_owner_id uuid not null references private.members(id),
 target_version text not null default '',
 reason text not null check(reason in ('spam','harassment','other')),
 description text not null,
 evidence jsonb not null,
 message_id uuid references private.messages(id),
 pin_id uuid references private.pins(id),
 icon_id uuid references private.street_icons(id),
 image_bucket text, image_path text,
 state text not null default 'pending' check(state in ('pending','handled','unnecessary')),
 created_at timestamptz not null default pg_catalog.clock_timestamp(), resolved_at timestamptz,
 check((state='pending')=(resolved_at is null)),
 check((target_kind in ('avatar','street_icon'))=(target_version<>''))
);
create unique index reports_pending_target on private.reports(reporter_id,target_kind,target_id,target_version) where state='pending';
create index on private.reports(target_owner_id);
create index on private.reports(message_id) where message_id is not null;
create index on private.reports(pin_id) where pin_id is not null;
create index on private.reports(icon_id) where icon_id is not null;
create index on private.reports(image_bucket,image_path) where image_path is not null;
create index on private.reports(created_at);
create index on private.reports(resolved_at) where resolved_at is not null;
alter table private.reports enable row level security;
revoke all on private.reports from public,anon,authenticated;

-- 通報行の存在が保存の印。対応済みでも消さない。P-16 は削除前にこの判定を使う。
create function private.report_retains(kind text,target uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from private.reports r where r.target_kind=kind and r.target_id=target);
$$;
create function private.report_retains_image(bucket text,path text) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from private.reports r where r.image_bucket=bucket and r.image_path=path);
$$;

create function private.safety_dispatch(viewer uuid,operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare target uuid; wanted boolean; answer jsonb;
begin
 if operation='block_list' then
  select coalesce(pg_catalog.jsonb_agg(private.pin_person(b.blocked_id) order by b.created_at desc,b.blocked_id),'[]') into answer
  from private.blocks b where b.blocker_id=viewer and private.visible_domain(viewer,null,b.blocked_id);
  return pg_catalog.jsonb_build_object('people',answer);
 end if;
 target:=private.input_uuid(payload,'id');
 if operation='profile_view' then
  if not private.visible_domain(viewer,null,target)
   or not exists(select 1 from private.members where id=target and suspended_at is null and withdrawn_at is null)
   or exists(select 1 from private.blocks where blocker_id=target and blocked_id=viewer) then perform private.fail('not_found'); end if;
  return pg_catalog.jsonb_build_object('person',private.pin_person(target),'blocked_by_me',
   exists(select 1 from private.blocks where blocker_id=viewer and blocked_id=target));
 end if;
 if target=viewer or pg_catalog.jsonb_typeof(payload->'blocked') is distinct from 'boolean' then perform private.fail('invalid_input'); end if;
 wanted:=(payload->>'blocked')::boolean;
 if not private.visible_domain(viewer,null,target) then perform private.fail('not_found'); end if;
 -- 既存のブロックは相手の停止・退会後も解除できる。
 if wanted and not exists(select 1 from private.members where id=target and suspended_at is null and withdrawn_at is null) then perform private.fail('not_found'); end if;
 if wanted then
  -- PIN の操作・期限切れ処理と同じ行ロックで参加解除を確定する。
  perform 1 from private.pins p where p.host_id in (viewer,target) order by p.id for update;
  insert into private.blocks(blocker_id,blocked_id) values(viewer,target) on conflict do nothing;
  delete from private.attendances a using private.pins p where a.pin_id=p.id
   and ((p.host_id=viewer and a.person_id=target) or (p.host_id=target and a.person_id=viewer));
  perform private.notification_remove_between(viewer,target);
 else
  delete from private.blocks where blocker_id=viewer and blocked_id=target;
 end if;
 return pg_catalog.jsonb_build_object('blocked',wanted);
end $$;

-- 差し替え後にも、運営が公開停止した版を新規通報の対象から除外する。
alter table private.retired_avatars add column hidden boolean not null default false;
create function private.retired_avatar_hidden() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 select p.avatar_hidden into new.hidden from private.profiles p where p.id=new.owner_id;
 new.hidden:=coalesce(new.hidden,false);
 return new;
end $$;
create trigger p14_retired_avatar_hidden before insert on private.retired_avatars
 for each row execute function private.retired_avatar_hidden();
revoke all on function private.retired_avatar_hidden() from public,anon,authenticated;

create function private.report_create(actor uuid,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare kind text:=payload->>'target_kind'; target uuid; owner_id uuid; ver text:='';
 description text:=''; reason text:=payload->>'reason'; evidence jsonb; bucket text; path text;
 m private.messages; p private.pins; icon private.street_icons; profile private.profiles;
 result uuid; t timestamptz; c jsonb:=private.constants();
begin
 target:=private.input_uuid(payload,'target_id');
 if pg_catalog.jsonb_typeof(payload->'target_kind') is distinct from 'string' or kind not in ('message','pin','avatar','street_icon')
  or pg_catalog.jsonb_typeof(payload->'reason') is distinct from 'string' or reason not in ('spam','harassment','other') then perform private.fail('invalid_input'); end if;
 if payload ? 'description' then
  if pg_catalog.jsonb_typeof(payload->'description') is distinct from 'string' then perform private.fail('invalid_input'); end if;
  description:=payload->>'description';
  if description ~ U&'[\0001-\0008\000B-\001F\007F-\009F]' then perform private.fail('invalid_input'); end if;
  description:=private.name_trim(description);
  if pg_catalog.char_length(description)>(c->>'report_description_max')::int then perform private.fail('invalid_input'); end if;
 end if;
 if kind in ('avatar','street_icon') then
  if pg_catalog.jsonb_typeof(payload->'version') is distinct from 'string' then perform private.fail('invalid_input'); end if;
  ver:=payload->>'version';
 elsif payload ? 'version' then perform private.fail('invalid_input');
 end if;
 if kind='message' then
  select * into m from private.messages where id=target for share;
  if not coalesce(private.chat_visible(actor,m),false) then perform private.fail('not_found'); end if;
  if m.kind='arrival' then perform private.fail('invalid_input'); end if;
  owner_id:=m.author_id;
  evidence:=pg_catalog.jsonb_build_object('message_id',m.id);
 elsif kind='pin' then
  select * into p from private.pins where id=target for share;
  if not coalesce(private.pin_visible(actor,p),false) then perform private.fail('not_found'); end if;
  owner_id:=p.host_id;
  evidence:=pg_catalog.jsonb_build_object('body',p.body,'place',p.place);
 elsif kind='avatar' then
  -- 差し替えと直列化。旧版は retired_avatars から同じ版のパスを選ぶ。
  select * into profile from private.profiles where id=target for share;
  owner_id:=target; bucket:='avatars';
  if profile.avatar_path is not null and private.utc(profile.avatar_version)=ver and not profile.avatar_hidden then
   path:=profile.avatar_path;
  else
   select a.path into path from private.retired_avatars a where a.owner_id=target and private.utc(a.version)=ver and not a.hidden;
  end if;
 else
  select * into icon from private.street_icons where id=target for share;
  owner_id:=icon.owner_id; bucket:='street-icons';
  if not private.visible_domain(actor,icon.street_id,owner_id) then perform private.fail('not_found'); end if;
  if not icon.hidden and icon.published_at is not null and private.utc(icon.published_at)=ver then path:=icon.path; end if;
 end if;
 if not private.visible_domain(actor,null,owner_id) or owner_id is null or private.blocked(actor,owner_id)
  or not exists(select 1 from private.members where id=owner_id and suspended_at is null and withdrawn_at is null) then perform private.fail('not_found'); end if;
 if owner_id=actor then perform private.fail('invalid_input'); end if;
 if kind in ('avatar','street_icon') then
  if path is null or not exists(select 1 from storage.objects o where o.bucket_id=bucket and o.name=path) then perform private.fail('not_found'); end if;
  evidence:=pg_catalog.jsonb_build_object('bucket',bucket,'path',path,'version',ver);
 end if;
 -- 同じ人の入口の Auth 行ロックで、重複確認と回数の判定を直列化する。
 select r.id into result from private.reports r where r.reporter_id=actor and r.target_kind=kind
  and r.target_id=target and r.target_version=ver and r.state='pending';
 if result is not null then return pg_catalog.jsonb_build_object('id',result); end if;
 t:=pg_catalog.clock_timestamp();
 if (select count(*) from private.rate_counters r where r.person_id=actor and r.kind='report_create'
  and r.created_at>t-pg_catalog.make_interval(secs=>(c->>'report_rate_seconds')::int))>=(c->>'report_rate_limit')::int then perform private.fail('rate_limited'); end if;
 insert into private.reports(reporter_id,target_kind,target_id,target_owner_id,target_version,reason,description,evidence,message_id,pin_id,icon_id,image_bucket,image_path)
 values(actor,kind,target,owner_id,ver,reason,description,evidence,m.id,p.id,icon.id,bucket,path) returning id into result;
 insert into private.rate_counters values(actor,'report_create',t);
 return pg_catalog.jsonb_build_object('id',result);
end $$;

create function private.report_image_readable(bucket text,path text) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from private.members m where m.id=private.image_session() and m.operator and not m.review
  and private.account_access(m.id)->>'status'='active'
  and exists(select 1 from private.reports r join private.members owner on owner.id=r.target_owner_id
   where r.image_bucket=bucket and r.image_path=path and not owner.review and owner.withdrawn_at is null));
$$;
create policy p14_report_image_select on storage.objects for select to authenticated using (
 storage.allow_only_operation('object.get_authenticated') and private.report_image_readable(bucket_id,name)
);
revoke all on function private.safety_dispatch(uuid,text,jsonb),private.report_create(uuid,jsonb),
 private.report_retains(text,uuid),private.report_retains_image(text,text),private.report_image_readable(text,text) from public,anon,authenticated;
grant execute on function private.report_image_readable(text,text) to authenticated;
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
 if operation='block_set' and pg_catalog.jsonb_typeof(payload->'id')='string'
  and payload->>'id' ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
  perform 1 from auth.users where id in (uid,(payload->>'id')::uuid) order by id for update;
 else
  perform 1 from auth.users where id=uid for update;
 end if;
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

