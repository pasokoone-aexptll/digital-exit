-- P-08: 街・ステッカー・範囲。
create or replace function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000,"command_lifetime_seconds":600,"command_rate_window_seconds":60,"command_rate_limit":120,"name_min":1,"name_max":10,"image_min_bytes":1,"image_max_bytes":2097152,"icon_upload_seconds":86400,"invite_days":7,"invite_weekly_limit":10,"invite_policy_max":1000,"operator_reason_min":1,"operator_reason_max":500,"sticker_name_min":1,"sticker_name_max":30,"sticker_id_length":16,"area_min_stickers":3,"area_min_square_meters":1}'::jsonb;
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
 ('op_area_publish','operator',true,array['ids','reason']);
$$;


create extension if not exists postgis with schema extensions;
-- P-04 の未使用の時刻列を、公開ごとに1増える版に変更する。
-- 範囲はまだない。万一既存値があれば破棄せず migration を止める。
do $$ begin
 if exists(select 1 from private.streets where area_version is not null) then
  raise exception 'area_version already populated';
 end if;
end $$;
alter table private.streets alter column area_version type bigint using null::bigint;
create table private.stickers (
 id uuid primary key default pg_catalog.gen_random_uuid(),
 sticker_id text not null unique,
 street_id uuid not null references private.streets(id),
 name text not null, place jsonb not null,
 state text not null default 'registered' check(state in ('registered','verified_locked','installed','published','suspended','replaced')),
 published_place jsonb,
 replacement_id uuid references private.stickers(id),
 created_at timestamptz not null default pg_catalog.clock_timestamp(),
 updated_at timestamptz not null default pg_catalog.clock_timestamp()
);
create index on private.stickers(street_id);
create index on private.stickers(replacement_id);
create table private.operator_log (
 id uuid primary key default pg_catalog.gen_random_uuid(),
 operator_id uuid not null references private.members(id),
 operation text not null, target_id uuid not null, reason text not null,
 created_at timestamptz not null default pg_catalog.clock_timestamp()
);
create index on private.operator_log(operator_id);
alter table private.stickers enable row level security;
alter table private.operator_log enable row level security;
revoke all on private.stickers, private.operator_log from public, anon, authenticated;

create function private.operator_require(person_id uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 if private.account_access(person_id)->>'status'<>'active' then perform private.fail('membership_required'); end if;
 if not exists(select 1 from private.members where id=person_id and operator) then perform private.fail('operator_required'); end if;
end $$;
create function private.operator_reason(payload jsonb) returns text
language plpgsql immutable security definer set search_path='' as $$
declare reason text;
begin
 if pg_catalog.jsonb_typeof(payload->'reason') is distinct from 'string' then perform private.fail('invalid_input'); end if;
 reason:=private.name_trim(payload->>'reason');
 if pg_catalog.char_length(reason) not between (private.constants()->>'operator_reason_min')::int and (private.constants()->>'operator_reason_max')::int
  or reason ~ U&'[\0001-\0008\000A-\001F\007F-\009F\2028\2029]'
 then perform private.fail('invalid_input'); end if;
 return reason;
end $$;
create function private.operator_record(person_id uuid, operation text, target_id uuid, reason text) returns void
language sql security definer set search_path='' as $$
 insert into private.operator_log(operator_id,operation,target_id,reason) values(person_id,operation,target_id,reason);
$$;
-- 定義はここだけ。x は東、y は北、単位 m。
create function private.street_projection() returns text
language sql immutable security definer set search_path='' as $$
 select '+proj=tmerc +lat_0=36 +lon_0=139.8333333 +k=0.9999 +x_0=0 +y_0=0 +ellps=WGS84 +units=m +no_defs';
$$;
create function private.sticker_place(value jsonb) returns jsonb
language plpgsql immutable security definer set search_path='' as $$
begin
 if pg_catalog.jsonb_typeof(value) is distinct from 'object' then perform private.fail('invalid_input'); end if;
 if pg_catalog.jsonb_typeof(value->'lat') is distinct from 'number' or pg_catalog.jsonb_typeof(value->'lon') is distinct from 'number'
  or exists(select 1 from pg_catalog.jsonb_object_keys(value) k where k not in ('lat','lon'))
 then perform private.fail('invalid_input'); end if;
 if (value->>'lat')::numeric not between -90 and 90 or (value->>'lon')::numeric not between -180 and 180 then perform private.fail('invalid_input'); end if;
 return value;
end $$;
create function private.sticker_row(s private.stickers) returns jsonb
language sql stable security definer set search_path='' as $$
 select pg_catalog.jsonb_build_object('id',s.id,'sticker_id',s.sticker_id,'name',s.name,'place',s.place,'state',s.state,'updated_at',private.utc(s.updated_at));
$$;
create function private.sticker_new(street uuid, name text, place jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare token text; b integer; bytes bytea; i integer; result uuid;
begin
 loop
  token:='';
  while pg_catalog.length(token)<(private.constants()->>'sticker_id_length')::int loop
   bytes:=extensions.gen_random_bytes((private.constants()->>'sticker_id_length')::int);
   for i in 0..pg_catalog.length(bytes)-1 loop
    b:=pg_catalog.get_byte(bytes,i);
    if b<252 then token:=token||pg_catalog.substr('0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ',b%36+1,1); end if;
    exit when pg_catalog.length(token)=(private.constants()->>'sticker_id_length')::int;
   end loop;
  end loop;
  begin
   insert into private.stickers(sticker_id,street_id,name,place) values('DX1-'||token,street,name,place) returning id into result;
   return result;
  exception when unique_violation then null;
  end;
 end loop;
end $$;
create function private.sticker_result(person_id uuid, result_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 perform private.operator_require(person_id);
 return coalesce((select pg_catalog.jsonb_build_object('id',s.id,'sticker_id',s.sticker_id)
 from private.stickers s join private.streets t on t.id=s.street_id where s.id=result_id and not t.review),
 pg_catalog.jsonb_build_object('id',result_id,'deleted',true));
end $$;
create function private.sticker_execute(person_id uuid, body jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare street uuid; name text; reason text; place jsonb; result uuid;
begin
 perform private.operator_require(person_id);
 if pg_catalog.jsonb_typeof(body) is distinct from 'object' then perform private.fail('invalid_input'); end if;
 if exists(select 1 from pg_catalog.jsonb_object_keys(body) k where k not in ('name','place','reason'))
  or pg_catalog.jsonb_typeof(body->'name') is distinct from 'string' then perform private.fail('invalid_input'); end if;
 reason:=private.operator_reason(body); name:=private.name_trim(body->>'name');
 if pg_catalog.char_length(name) not between (private.constants()->>'sticker_name_min')::int and (private.constants()->>'sticker_name_max')::int
  or name !~ '^[A-Za-z0-9 -]+$' then perform private.fail('invalid_input'); end if;
 if private.content_blocked(name) then perform private.fail('content_blocked'); end if;
 place:=private.sticker_place(body->'place');
 select id into strict street from private.streets where not review for update;
 result:=private.sticker_new(street,name,place);
 perform private.operator_record(person_id,'sticker_create',result,reason);
 return result;
end $$;
create or replace function private.command_handlers()
returns table(kind text, execute_function regproc, result_function regproc)
language sql immutable security definer set search_path='' as $$
 select k,case k when 'invite_create' then 'private.invite_execute'::regproc when 'sticker_create' then 'private.sticker_execute'::regproc end,
 case k when 'invite_create' then 'private.invite_result'::regproc when 'sticker_create' then 'private.sticker_result'::regproc end
 from pg_catalog.unnest(array['invite_create','chat_send','pin_create','pin_edit','pin_delete','pin_attend','sticker_create']) k;
$$;
create function private.street_area(street uuid, ids jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare selected uuid[]; hull extensions.geometry; ll extensions.geometry; xy jsonb; lat_lon jsonb;
begin
 if pg_catalog.jsonb_typeof(ids) is distinct from 'array' then perform private.fail('invalid_input'); end if;
 if exists(select 1 from pg_catalog.jsonb_array_elements(ids) v where pg_catalog.jsonb_typeof(v)<>'string' or v#>>'{}' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') then perform private.fail('invalid_input'); end if;
 select pg_catalog.array_agg(distinct (v#>>'{}')::uuid) into selected from pg_catalog.jsonb_array_elements(ids) v;
 if coalesce(pg_catalog.cardinality(selected),0)<(private.constants()->>'area_min_stickers')::int then perform private.fail('invalid_input'); end if;
 if (select count(*) from private.stickers where id=any(selected) and street_id=street and state in ('installed','published'))<>pg_catalog.cardinality(selected) then perform private.fail('invalid_input'); end if;
 begin
  select extensions.st_forcepolygonccw(extensions.st_convexhull(extensions.st_collect(
   extensions.st_transform(extensions.st_setsrid(extensions.st_makepoint((place->>'lon')::float8,(place->>'lat')::float8),4326),private.street_projection()))))
   into hull from private.stickers where id=any(selected) and street_id=street;
 exception when internal_error then perform private.fail('invalid_input'); end;
 if extensions.st_area(hull)<(private.constants()->>'area_min_square_meters')::float8 then perform private.fail('invalid_input'); end if;
 ll:=extensions.st_transform(hull,private.street_projection(),4326);
 select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('x',extensions.st_x(extensions.st_pointn(extensions.st_exteriorring(hull),n)),
 'y',extensions.st_y(extensions.st_pointn(extensions.st_exteriorring(hull),n))) order by n),
 pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('lat',extensions.st_y(extensions.st_pointn(extensions.st_exteriorring(ll),n)),
 'lon',extensions.st_x(extensions.st_pointn(extensions.st_exteriorring(ll),n))) order by n)
 into xy,lat_lon from pg_catalog.generate_series(1,extensions.st_npoints(hull)-1) n;
 return pg_catalog.jsonb_build_object('area',lat_lon,'xy',xy);
end $$;
create function private.street_dispatch(person_id uuid, operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare street private.streets; s private.stickers; reason text; area jsonb; result jsonb; new_id uuid;
begin
 if operation='street_get' then
  select t.* into strict street from private.streets t join private.members m on m.review=t.review where m.id=person_id;
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('name',name,'lat',published_place->'lat','lon',published_place->'lon') order by id),'[]'::jsonb)
   into result from private.stickers where street_id=street.id and published_place is not null;
  return pg_catalog.jsonb_build_object('id',street.id,'name',street.name,'area_version',street.area_version,'area',street.area_lat_lon,'stickers',result,'my_visit_count',0);
 end if;
 perform private.operator_require(person_id);
 -- すべてのステッカー変更・公開を街の行で直列化。仮表示も同じスナップショットで作る。
 select * into strict street from private.streets where not review for update;
 if operation='op_stickers' then
  select coalesce(pg_catalog.jsonb_agg(private.sticker_row(x) order by x.created_at,x.id),'[]'::jsonb) into result from private.stickers x where street_id=street.id;
  return pg_catalog.jsonb_build_object('stickers',result,'area_version',street.area_version);
 end if;
 if operation<>'op_area_preview' then reason:=private.operator_reason(payload); end if;
 if operation in ('op_area_preview','op_area_publish') then
  area:=private.street_area(street.id,payload->'ids');
  if operation='op_area_preview' then return area-'xy'; end if;
  update private.streets set area_version=coalesce(area_version,0)+1,area_lat_lon=area->'area',area_xy=area->'xy' where id=street.id returning * into street;
  update private.stickers set published_place=null,state=case when state='published' then 'installed' else state end,
   updated_at=case when state='published' then pg_catalog.clock_timestamp() else updated_at end where street_id=street.id and published_place is not null;
  update private.stickers set state='published',published_place=place,updated_at=pg_catalog.clock_timestamp()
   where street_id=street.id and id in (select (v#>>'{}')::uuid from pg_catalog.jsonb_array_elements(payload->'ids') v);
  perform private.operator_record(person_id,operation,street.id,reason);
  return pg_catalog.jsonb_build_object('area_version',street.area_version,'area',street.area_lat_lon);
 end if;
 if pg_catalog.jsonb_typeof(payload->'id') is distinct from 'string' or payload->>'id' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then perform private.fail('invalid_input'); end if;
 select * into s from private.stickers where id=(payload->>'id')::uuid and street_id=street.id for update;
 if not found then perform private.fail('not_found'); end if;
 if operation='op_sticker_step' then
  if pg_catalog.jsonb_typeof(payload->'step') is distinct from 'string' or payload->>'step' not in ('verified_locked','installed')
   or s.state in ('suspended','replaced') or (s.state='registered' and payload->>'step'='installed') then perform private.fail('invalid_input'); end if;
  if s.state='registered' or (s.state='verified_locked' and payload->>'step'='installed') then
   update private.stickers set state=payload->>'step',updated_at=pg_catalog.clock_timestamp() where id=s.id returning * into s;
  end if;
 elsif operation='op_sticker_move' then
  if s.state in ('suspended','replaced') then perform private.fail('invalid_input'); end if;
  update private.stickers set place=private.sticker_place(payload->'place'),updated_at=pg_catalog.clock_timestamp() where id=s.id returning * into s;
 elsif operation='op_sticker_suspend' then
  if s.state='replaced' then perform private.fail('invalid_input'); end if;
  if s.state<>'suspended' then update private.stickers set state='suspended',updated_at=pg_catalog.clock_timestamp() where id=s.id returning * into s; end if;
 elsif operation='op_sticker_replace' then
  new_id:=s.replacement_id;
  if s.state<>'replaced' then
   new_id:=private.sticker_new(street.id,s.name,s.place);
   update private.stickers set state='replaced',replacement_id=new_id,updated_at=pg_catalog.clock_timestamp() where id=s.id;
  end if;
 end if;
 perform private.operator_record(person_id,operation,s.id,reason);
 if operation='op_sticker_replace' then return private.sticker_result(person_id,new_id); end if;
 return private.sticker_row(s);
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
 return result || jsonb_build_object('server_time',private.utc(clock_timestamp()));
exception when sqlstate 'PT401' or sqlstate 'PT403' or sqlstate 'PT404' or sqlstate 'PT409' or sqlstate 'PT422' or sqlstate 'PT429' then raise;
 when others then
  -- 中身・個人情報は記録しない。
  raise log 'street_api request_failed SQLSTATE=%', sqlstate;
  perform private.fail('request_failed');
end $$;
revoke all on function public.street_api(text,jsonb) from public, anon, authenticated;
grant execute on function public.street_api(text,jsonb) to anon, authenticated;