-- P-09: 入街と滞在。本人の auth.users 行ロックは既存の入口で取得する。
create or replace function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000,"command_lifetime_seconds":600,"command_rate_window_seconds":60,"command_rate_limit":120,"name_min":1,"name_max":10,"image_min_bytes":1,"image_max_bytes":2097152,"icon_upload_seconds":86400,"invite_days":7,"invite_weekly_limit":10,"invite_policy_max":1000,"operator_reason_min":1,"operator_reason_max":500,"sticker_name_min":1,"sticker_name_max":30,"sticker_id_length":16,"area_min_stickers":3,"area_min_square_meters":1,"attempt_seconds":120,"attempt_rate_seconds":60,"attempt_rate_limit":10,"visit_seconds":10800,"level_seconds":1800,"arrival_suppression_seconds":600,"observation_past_seconds":120,"observation_future_seconds":5,"presence_seconds":600,"presence_grid_m":10,"presence_grid_tolerance_m":0.001}'::jsonb;
$$;

create or replace function private.operations() returns table(name text, audience text, blocked_when_inactive boolean, keys text[])
language sql immutable security definer set search_path = '' as $$
 values ('time','login',false,array[]::text[]),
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
 ('visit_get','cleanup',false,array[]::text[]),
 ('checkin_prepare','active',true,array['sticker_id']),
 ('checkin_commit','active',true,array['attempt_id']),
 ('checkin_cancel','cleanup',false,array['attempt_id']),
 ('checkin_result','cleanup',false,array['attempt_id']),
 ('visit_observe','active',true,array['visit_id','seq','area_version','observed_at','accuracy_m','verdict','mode_version','point']),
 ('visit_end','cleanup',false,array['visit_id','reason']),
 ('presence_mode_set','active',true,array['ghost','request_id','mode_version','visit_id','seq','area_version','observed_at','accuracy_m','verdict','point']);
$$;

alter table private.members
 add column ghost_preference boolean not null default false,
 add column mode_version bigint not null default 0,
 add column visit_version bigint not null default 0;
create table private.visits (
 id uuid primary key default pg_catalog.gen_random_uuid(),
 person_id uuid not null references private.members(id),
 street_id uuid not null references private.streets(id),
 writer_session uuid not null,
 state text not null default 'active' check(state in ('active','ended','expired')),
 expires_at timestamptz not null,
 last_seq bigint not null default 0,
 ghost boolean not null, mode_version bigint not null,
 entered_at timestamptz not null default pg_catalog.clock_timestamp(),
 ended_at timestamptz, end_reason text
);
create unique index visits_one_active on private.visits(person_id) where state='active';
create index visits_person_street_entered on private.visits(person_id,street_id,entered_at desc);
create index visits_street on private.visits(street_id);
alter table private.members add column latest_visit_id uuid references private.visits(id);
create table private.checkin_attempts (
 id uuid primary key default pg_catalog.gen_random_uuid(),
 person_id uuid not null references private.members(id), session_id uuid not null,
 sticker_id uuid not null references private.stickers(id),
 created_at timestamptz not null, accept_until timestamptz not null,
 visit_version bigint not null,
 state text not null default 'pending' check(state in ('pending','succeeded','canceled','expired')),
 result jsonb, visit_id uuid references private.visits(id), entered boolean
);
create index attempts_person_created on private.checkin_attempts(person_id,created_at);
create index on private.checkin_attempts(sticker_id);
create index on private.checkin_attempts(visit_id);
create table private.visit_counts (
 person_id uuid not null references private.members(id), street_id uuid not null references private.streets(id),
 count bigint not null default 0 check(count>=0), primary key(person_id,street_id)
);
create index on private.visit_counts(street_id);
create table private.presence (
 person_id uuid primary key references private.members(id),
 visit_id uuid not null unique references private.visits(id),
 point jsonb not null, received_at timestamptz not null, expires_at timestamptz not null
);
create table private.messages (
 id uuid primary key default pg_catalog.gen_random_uuid(),
 street_id uuid not null references private.streets(id),
 author_id uuid not null references private.members(id),
 kind text not null check(kind in ('arrival')),
 created_at timestamptz not null default pg_catalog.clock_timestamp(), deleted_at timestamptz
);
create index on private.messages(street_id,created_at desc,id);
create index on private.messages(author_id);
-- 成功だけを記録。位置は応答に含まれず、再送用の表にも残さない。
create table private.presence_mode_requests (
 person_id uuid not null references private.members(id), request_id uuid not null,
 result jsonb not null, primary key(person_id,request_id)
);
do $$ declare t text; begin
 foreach t in array array['visits','checkin_attempts','visit_counts','presence','messages','presence_mode_requests'] loop
  execute pg_catalog.format('alter table private.%I enable row level security',t);
  execute pg_catalog.format('revoke all on private.%I from public, anon, authenticated',t);
 end loop;
end $$;

create function private.visit_json(v private.visits, session_id uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select case when v.id is null then 'null'::jsonb else pg_catalog.jsonb_build_object(
  'id',v.id,'street_id',v.street_id,
  'state',case when v.state='active' and v.expires_at<=pg_catalog.statement_timestamp() then 'expired' else v.state end,
  'is_writer',v.writer_session=session_id,'expires_at',private.utc(v.expires_at),'last_seq',v.last_seq,
  'ghost',v.ghost,'level',case when v.state='active' and v.expires_at>pg_catalog.statement_timestamp() and not v.ghost
   then 1+pg_catalog.floor(extract(epoch from (pg_catalog.statement_timestamp()-v.entered_at))/(private.constants()->>'level_seconds')::numeric) else null end,
  'entered_at',private.utc(v.entered_at)) end;
$$;
create function private.visit_finish(visit_id uuid, reason text) returns void
language plpgsql security definer set search_path='' as $$
declare person uuid;
begin
 update private.visits set state=case when reason='expired' then 'expired' else 'ended' end,
  ended_at=pg_catalog.statement_timestamp(),end_reason=reason where id=visit_id and state='active' returning person_id into person;
 if found then
  delete from private.presence where person_id=person;
  update private.members set visit_version=visit_version+1 where id=person;
 end if;
end $$;
create function private.visit_current(person_id uuid) returns private.visits
language sql stable security definer set search_path='' as $$
 select v.* from private.members m join private.visits v on v.id=m.latest_visit_id where m.id=person_id;
$$;
create function private.visit_status(person_id uuid, session_id uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select pg_catalog.jsonb_build_object('visit',private.visit_json(private.visit_current(person_id),session_id),
  'ghost_preference',coalesce(m.ghost_preference,false),'mode_version',coalesce(m.mode_version,0))
 from (select 1) x left join private.members m on m.id=person_id;
$$;
create function private.input_uuid(payload jsonb, key text) returns uuid
language plpgsql immutable security definer set search_path='' as $$
begin
 if pg_catalog.jsonb_typeof(payload->key) is distinct from 'string' then perform private.fail('invalid_input'); end if;
 return (payload->>key)::uuid;
exception when invalid_text_representation then perform private.fail('invalid_input');
end $$;
create function private.input_integer(payload jsonb, key text) returns bigint
language plpgsql immutable security definer set search_path='' as $$
begin
 if pg_catalog.jsonb_typeof(payload->key) is distinct from 'number' or (payload->>key)::numeric<0
  or (payload->>key)::numeric<>pg_catalog.trunc((payload->>key)::numeric) then perform private.fail('invalid_input'); end if;
 return (payload->>key)::bigint;
exception when numeric_value_out_of_range then perform private.fail('invalid_input');
end $$;
-- 通常の観測とゴースト解除で共用。副作用は検査の後だけ。
create function private.visit_observation(v private.visits, payload jsonb, session_id uuid, restoring boolean default false) returns text
language plpgsql security definer set search_path='' as $$
declare seq bigint; version bigint; mode bigint; measured timestamptz; point jsonb; axis text; coord numeric;
 c jsonb:=private.constants(); t timestamptz:=pg_catalog.statement_timestamp();
begin
 if v.id is null or v.state<>'active' or v.expires_at<=t then perform private.fail('inactive_visit'); end if;
 if v.writer_session<>session_id then perform private.fail('wrong_writer'); end if;
 seq:=private.input_integer(payload,'seq'); version:=private.input_integer(payload,'area_version'); mode:=private.input_integer(payload,'mode_version');
 if private.input_uuid(payload,'visit_id')<>v.id then perform private.fail('inactive_visit'); end if;
 if mode<>v.mode_version then perform private.fail('version_conflict'); end if;
 perform 1 from private.streets where id=v.street_id and area_version=version for share;
 if not found then perform private.fail('area_changed'); end if;
 if pg_catalog.jsonb_typeof(payload->'observed_at') is distinct from 'string' or payload->>'observed_at' !~ '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?Z$'
  or pg_catalog.jsonb_typeof(payload->'accuracy_m') is distinct from 'number'
  or (payload->>'accuracy_m')::numeric<0
  or pg_catalog.jsonb_typeof(payload->'verdict') is distinct from 'string' or payload->>'verdict' not in ('inside','outside')
 then perform private.fail('invalid_input'); end if;
 begin measured:=(payload->>'observed_at')::timestamptz;
 exception when invalid_datetime_format or datetime_field_overflow then perform private.fail('invalid_input'); end;
 if measured<t-(c->>'observation_past_seconds')::int*interval '1 second'
  or measured>t+(c->>'observation_future_seconds')::int*interval '1 second' then perform private.fail('stale_observation'); end if;
 if payload ? 'point' then
  point:=payload->'point';
  if (v.ghost and not restoring) or payload->>'verdict'<>'inside'
   or pg_catalog.jsonb_typeof(point) is distinct from 'object' then perform private.fail('invalid_input'); end if;
  if not(point ?& array['x','y']) or exists(select 1 from pg_catalog.jsonb_object_keys(point) k where k not in ('x','y')) then perform private.fail('invalid_input'); end if;
  foreach axis in array array['x','y'] loop
   if pg_catalog.jsonb_typeof(point->axis) is distinct from 'number' then perform private.fail('invalid_input'); end if;
   coord:=(point->>axis)::numeric;
   if abs(coord-((pg_catalog.round((coord-(c->>'presence_grid_m')::numeric/2)/(c->>'presence_grid_m')::numeric))*(c->>'presence_grid_m')::numeric+(c->>'presence_grid_m')::numeric/2))>(c->>'presence_grid_tolerance_m')::numeric
   then perform private.fail('invalid_input'); end if;
  end loop;
 end if;
 if restoring and (payload->>'verdict'<>'inside' or not(payload ? 'point')) then perform private.fail('invalid_input'); end if;
 if seq<=v.last_seq then
  if restoring then perform private.fail('stale_observation'); end if;
  return 'ignored';
 end if;
 update private.visits set last_seq=seq where id=v.id;
 if payload->>'verdict'='outside' then perform private.visit_finish(v.id,'outside'); return 'ended'; end if;
 update private.visits set expires_at=t+(c->>'visit_seconds')::int*interval '1 second' where id=v.id;
 if point is not null then
  insert into private.presence(person_id,visit_id,point,received_at,expires_at)
   values(v.person_id,v.id,point,t,t+(c->>'presence_seconds')::int*interval '1 second')
  on conflict(person_id) do update set visit_id=excluded.visit_id,point=excluded.point,received_at=excluded.received_at,expires_at=excluded.expires_at;
 elsif not v.ghost then
  update private.presence set received_at=t,expires_at=t+(c->>'presence_seconds')::int*interval '1 second' where person_id=v.person_id and visit_id=v.id;
 end if;
 return 'accepted';
end $$;

create function private.visit_dispatch(person_id uuid, operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare sid uuid:=(auth.jwt()->>'session_id')::uuid; m private.members; v private.visits; a private.checkin_attempts;
 s private.stickers; street private.streets; id uuid; reply jsonb; verdict text; entered boolean; total bigint; previous timestamptz;
 c jsonb:=private.constants(); t timestamptz:=pg_catalog.statement_timestamp(); ghost boolean; mode bigint;
begin
 select * into m from private.members where members.id=person_id;
 v:=private.visit_current(person_id);
 -- 期限切れを読み取りで明示し、書き込みでも再開させない。清掃は P-16。
 if operation='visit_get' then return private.visit_status(person_id,sid); end if;
 if operation='presence_mode_set' then
  id:=private.input_uuid(payload,'request_id');
  select r.result into reply from private.presence_mode_requests r where r.person_id=visit_dispatch.person_id and request_id=id;
  if found then return reply; end if;
  mode:=private.input_integer(payload,'mode_version');
  if pg_catalog.jsonb_typeof(payload->'ghost') is distinct from 'boolean' then perform private.fail('invalid_input'); end if;
  ghost:=(payload->>'ghost')::boolean;
  if v.state='active' and v.expires_at>t and v.writer_session<>sid then perform private.fail('wrong_writer'); end if;
  if mode<>m.mode_version then perform private.fail('version_conflict'); end if;
  if v.state='active' and v.expires_at>t and not ghost then
   perform private.visit_observation(v,payload,sid,true);
  elsif payload ?| array['visit_id','seq','area_version','observed_at','accuracy_m','verdict','point'] then
   if v.id is not null and (v.state<>'active' or v.expires_at<=t) then perform private.fail('inactive_visit'); end if;
   perform private.fail('invalid_input');
  end if;
  update private.members set ghost_preference=ghost,mode_version=members.mode_version+1 where members.id=person_id;
  if v.state='active' and v.expires_at>t then
   update private.visits set ghost=visit_dispatch.ghost,mode_version=m.mode_version+1 where visits.id=v.id;
  end if;
  if ghost then delete from private.presence where presence.person_id=visit_dispatch.person_id; end if;
  reply:=private.visit_status(person_id,sid);
  insert into private.presence_mode_requests values(person_id,id,reply);
  return reply;
 end if;
 if operation in ('visit_observe','visit_end') then
  id:=private.input_uuid(payload,'visit_id');
  select * into v from private.visits where visits.id=id and visits.person_id=visit_dispatch.person_id;
  if operation='visit_observe' then
   verdict:=private.visit_observation(v,payload,sid);
   select * into v from private.visits where visits.id=id;
   return pg_catalog.jsonb_build_object('result',verdict,'visit',private.visit_json(v,sid));
  end if;
  if payload->>'reason' is null or payload->>'reason' not in ('manual','logout','outside') then perform private.fail('invalid_input'); end if;
  if v.id is null then return '{"ended":true}'::jsonb; end if;
  if v.writer_session<>sid then perform private.fail('wrong_writer'); end if;
  perform private.visit_finish(v.id,case when v.expires_at<=t then 'expired' else payload->>'reason' end);
  select * into v from private.visits where visits.id=id;
  return pg_catalog.jsonb_build_object('ended',true,'visit',private.visit_json(v,sid));
 end if;
 if operation='checkin_prepare' then
  if pg_catalog.jsonb_typeof(payload->'sticker_id') is distinct from 'string'
   or payload->>'sticker_id' !~ ('^DX1-[0-9A-Z]{'||(c->>'sticker_id_length')||'}$') then perform private.fail('invalid_input'); end if;
  select st.* into street from private.streets st where st.review=m.review for share;
  select * into s from private.stickers where sticker_id=payload->>'sticker_id' and street_id=street.id;
  if s.id is null or s.state<>'published' then perform private.fail('inactive_sticker'); end if;
  if street.area_version is null or street.area_lat_lon is null then perform private.fail('area_unpublished'); end if;
  if (select count(*) from private.checkin_attempts ca where ca.person_id=visit_dispatch.person_id
   and created_at>t-(c->>'attempt_rate_seconds')::int*interval '1 second') >= (c->>'attempt_rate_limit')::int then perform private.fail('rate_limited'); end if;
  if v.state='active' and v.expires_at<=t then
   perform private.visit_finish(v.id,'expired');
   select * into m from private.members where members.id=person_id;
  end if;
  insert into private.checkin_attempts(person_id,session_id,sticker_id,created_at,accept_until,visit_version)
   values(person_id,sid,s.id,t,t+(c->>'attempt_seconds')::int*interval '1 second',m.visit_version) returning * into a;
  return pg_catalog.jsonb_build_object('attempt_id',a.id,'accept_until',private.utc(a.accept_until),'sticker_name',s.name);
 end if;
 id:=private.input_uuid(payload,'attempt_id');
 select * into a from private.checkin_attempts ca where ca.id=id and ca.person_id=visit_dispatch.person_id and session_id=sid;
 if not found then perform private.fail('not_found'); end if;
 if operation='checkin_result' then
  if a.visit_id is not null then select * into v from private.visits where visits.id=a.visit_id; end if;
  return pg_catalog.jsonb_build_object('state',case when a.state='pending' and a.accept_until<t then 'expired' else a.state end,'visit',private.visit_json(v,sid));
 end if;
 if operation='checkin_cancel' then
  if a.accept_until<t then return pg_catalog.jsonb_build_object('canceled',false,'visit',private.visit_json(v,sid)); end if;
  if a.state='pending' then update private.checkin_attempts set state='canceled' where checkin_attempts.id=a.id;
  elsif a.state='succeeded' and a.entered then
   select * into v from private.visits where visits.id=a.visit_id;
   if v.writer_session=sid then perform private.visit_finish(v.id,'canceled'); end if;
  end if;
  return pg_catalog.jsonb_build_object('canceled',true,'visit',private.visit_json(private.visit_current(person_id),sid));
 end if;
 if a.state='succeeded' then return a.result; end if;
 if a.state<>'pending' or a.accept_until<t then perform private.fail('attempt_expired'); end if;
 if m.visit_version<>a.visit_version or (v.state='active' and v.expires_at<=t) then perform private.fail('version_conflict'); end if;
 select st.* into street from private.streets st join private.stickers sk on sk.street_id=st.id where sk.id=a.sticker_id for share of st;
 select * into s from private.stickers where stickers.id=a.sticker_id;
 if s.state<>'published' then perform private.fail('inactive_sticker'); end if;
 entered:=v.id is null or v.state<>'active' or v.street_id<>s.street_id;
 if entered then
  if v.state='active' then perform private.visit_finish(v.id,'other_street'); end if;
  select max(entered_at) into previous from private.visits where visits.person_id=visit_dispatch.person_id and street_id=s.street_id;
  insert into private.visits(person_id,street_id,writer_session,expires_at,ghost,mode_version,entered_at)
   values(person_id,s.street_id,sid,t+(c->>'visit_seconds')::int*interval '1 second',m.ghost_preference,m.mode_version,t) returning * into v;
  update private.members set latest_visit_id=v.id,visit_version=members.visit_version+1 where members.id=person_id;
  insert into private.visit_counts(person_id,street_id,count) values(person_id,s.street_id,1)
   on conflict(person_id,street_id) do update set count=private.visit_counts.count+1;
  if not v.ghost and (previous is null or t-previous>(c->>'arrival_suppression_seconds')::int*interval '1 second') then
   insert into private.messages(street_id,author_id,kind,created_at) values(s.street_id,person_id,'arrival',t);
  end if;
 else
  update private.visits set writer_session=sid where visits.id=v.id returning * into v;
 end if;
 select count into total from private.visit_counts vc where vc.person_id=visit_dispatch.person_id and street_id=s.street_id;
 reply:=pg_catalog.jsonb_build_object('visit',private.visit_json(v,sid),'entered',entered,'visit_count',total);
 update private.checkin_attempts set state='succeeded',result=reply,visit_id=v.id,entered=visit_dispatch.entered where checkin_attempts.id=a.id;
 return reply;
end $$;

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
 -- Auth 行のロックで同意・辞退・将来の会員化を直列化する。
 perform 1 from auth.users where id = uid for update;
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
 when 'visit_get','checkin_prepare','checkin_commit','checkin_cancel','checkin_result','visit_observe','visit_end','presence_mode_set' then result := private.visit_dispatch(uid,operation,payload);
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
revoke all on function public.street_api(text,jsonb) from public, anon, authenticated;
grant execute on function public.street_api(text,jsonb) to anon, authenticated;
revoke all on function private.visit_json(private.visits,uuid) from public, anon, authenticated;
revoke all on function private.visit_finish(uuid,text) from public, anon, authenticated;
revoke all on function private.visit_current(uuid) from public, anon, authenticated;
revoke all on function private.visit_status(uuid,uuid) from public, anon, authenticated;
revoke all on function private.input_uuid(jsonb,text) from public, anon, authenticated;
revoke all on function private.input_integer(jsonb,text) from public, anon, authenticated;
revoke all on function private.visit_observation(private.visits,jsonb,uuid,boolean) from public, anon, authenticated;
revoke all on function private.visit_dispatch(uuid,text,jsonb) from public, anon, authenticated;
