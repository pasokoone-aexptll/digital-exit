-- P-06: プロフィール・街のアイコンと非公開の画像。
create or replace function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000,"command_lifetime_seconds":600,"command_rate_window_seconds":60,"command_rate_limit":120,"name_min":1,"name_max":10,"image_min_bytes":1,"image_max_bytes":2097152,"icon_upload_seconds":86400}'::jsonb;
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
 ('street_icon_publish','setup',true,array['id']);
$$;


-- Unicode 17.0.0: https://www.unicode.org/Public/17.0.0/ucd/emoji/emoji-data.txt
-- Extended_Pictographic / Emoji_Presentation / Regional_Indicator と仕様の単独禁止文字。
create function private.name_trim(value text) returns text
language sql immutable strict security definer set search_path='' as $$
 select pg_catalog.btrim(value,U&'\0009\000A\000B\000C\000D\001C\001D\001E\001F\0020\0085\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000');
$$;
create function private.name_invalid(value text) returns boolean
language sql immutable strict security definer set search_path='' as $$
 select value ~ U&'[\0001-\0020\0040\007F-\00A0\00A9\00AE\1680\2000-\200A\200D\2028-\2029\202F\203C\2049\205F\20E3\2122\2139\2194-\2199\21A9-\21AA\231A-\231B\2328\23CF\23E9-\23F3\23F8-\23FA\24C2\25AA-\25AB\25B6\25C0\25FB-\25FE\2600-\2604\260E\2611\2614-\2615\2618\261D\2620\2622-\2623\2626\262A\262E-\262F\2638-\263A\2640\2642\2648-\2653\265F-\2660\2663\2665-\2666\2668\267B\267E-\267F\2692-\2697\2699\269B-\269C\26A0-\26A1\26A7\26AA-\26AB\26B0-\26B1\26BD-\26BE\26C4-\26C5\26C8\26CE-\26CF\26D1\26D3-\26D4\26E9-\26EA\26F0-\26F5\26F7-\26FA\26FD\2702\2705\2708-\270D\270F\2712\2714\2716\271D\2721\2728\2733-\2734\2744\2747\274C\274E\2753-\2755\2757\2763-\2764\2795-\2797\27A1\27B0\27BF\2934-\2935\2B05-\2B07\2B1B-\2B1C\2B50\2B55\3000\3030\303D\3297\3299\FE0F\+01F004\+01F02C-\+01F02F\+01F094-\+01F09F\+01F0AF-\+01F0B0\+01F0C0\+01F0CF-\+01F0D0\+01F0F6-\+01F0FF\+01F170-\+01F171\+01F17E-\+01F17F\+01F18E\+01F191-\+01F19A\+01F1AE-\+01F1FF\+01F201-\+01F20F\+01F21A\+01F22F\+01F232-\+01F23A\+01F23C-\+01F23F\+01F249-\+01F25F\+01F266-\+01F321\+01F324-\+01F393\+01F396-\+01F397\+01F399-\+01F39B\+01F39E-\+01F3F0\+01F3F3-\+01F3F5\+01F3F7-\+01F4FD\+01F4FF-\+01F53D\+01F549-\+01F54E\+01F550-\+01F567\+01F56F-\+01F570\+01F573-\+01F57A\+01F587\+01F58A-\+01F58D\+01F590\+01F595-\+01F596\+01F5A4-\+01F5A5\+01F5A8\+01F5B1-\+01F5B2\+01F5BC\+01F5C2-\+01F5C4\+01F5D1-\+01F5D3\+01F5DC-\+01F5DE\+01F5E1\+01F5E3\+01F5E8\+01F5EF\+01F5F3\+01F5FA-\+01F64F\+01F680-\+01F6C5\+01F6CB-\+01F6D2\+01F6D5-\+01F6E5\+01F6E9\+01F6EB-\+01F6F0\+01F6F3-\+01F6FF\+01F7DA-\+01F7FF\+01F80C-\+01F80F\+01F848-\+01F84F\+01F85A-\+01F85F\+01F888-\+01F88F\+01F8AE-\+01F8AF\+01F8BC-\+01F8BF\+01F8C2-\+01F8CF\+01F8D9-\+01F8FF\+01F90C-\+01F93A\+01F93C-\+01F945\+01F947-\+01F9FF\+01FA58-\+01FA5F\+01FA6E-\+01FAFF\+01FC00-\+01FFFD]';
$$;

alter table private.profiles add column avatar_upload_path text;
alter table private.street_icons add column published_at timestamptz;
alter table private.street_icons add column retired_at timestamptz;
-- P-16 の削除処理で、差し替え時刻と元のパスを参照する。
create table private.retired_avatars (
 path text primary key, owner_id uuid not null references private.members(id),
 version timestamptz, retired_at timestamptz not null
);
create table private.daily_icons (
 person_id uuid not null references private.members(id),
 street_id uuid not null references private.streets(id),
 day date not null, icon_id uuid references private.street_icons(id) on delete set null,
 primary key(person_id,street_id)
);
alter table private.retired_avatars enable row level security;
alter table private.daily_icons enable row level security;
revoke all on private.retired_avatars,private.daily_icons from public,anon,authenticated;
create index on private.daily_icons(icon_id);
create index on private.retired_avatars(owner_id);
create index on private.street_icons(street_id) where published;

-- P-07 で中身だけを差し替える。使用の記録もこの照合と同じトランザクション内。
create function private.invite_validate(person_id uuid, code text) returns boolean
language sql security definer set search_path='' as $$ select false; $$;

create function private.profile_result(person_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p private.profiles;
begin
 insert into private.profiles(id,avatar_upload_path)
 values(person_id,person_id::text||'/'||pg_catalog.gen_random_uuid()::text||'.jpg')
 on conflict(id) do update set avatar_upload_path=coalesce(private.profiles.avatar_upload_path,excluded.avatar_upload_path)
 returning * into p;
 return pg_catalog.jsonb_build_object('name',p.name,'avatar_path',case when not p.avatar_hidden then p.avatar_path end,
 'avatar_version',case when not p.avatar_hidden then private.utc(p.avatar_version) end,'avatar_upload_path',p.avatar_upload_path);
end $$;

create function private.image_valid(bucket text, path text) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from storage.objects o where o.bucket_id=bucket and o.name=path
  and o.metadata->>'mimetype'='image/jpeg'
  and case when o.metadata->>'size' ~ '^[0-9]+$' then (o.metadata->>'size')::numeric
      between (private.constants()->>'image_min_bytes')::int and (private.constants()->>'image_max_bytes')::int else false end);
$$;

create function private.icon_result(person_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare street uuid; today date; checked_at timestamptz:=pg_catalog.clock_timestamp();
 d private.daily_icons; i private.street_icons; contribution private.street_icons; choose boolean;
begin
 select s.id into strict street from private.streets s join private.members m on m.review=s.review where m.id=person_id;
 today := (checked_at at time zone 'Asia/Tokyo')::date;
 select * into d from private.daily_icons where daily_icons.person_id=icon_result.person_id and street_id=street for update;
 choose := not found or d.day<>today;
 if not choose and d.icon_id is not null then
  select * into i from private.street_icons where id=d.icon_id;
  -- 運営が止めた版は、その日は再抽選しない。
  if not i.hidden then
   choose := not i.published or exists(select 1 from private.members m where m.id=i.owner_id and (m.suspended_at is not null or m.withdrawn_at is not null));
  end if;
 end if;
 if choose then
  select x.* into i from private.street_icons x join private.members m on m.id=x.owner_id
   where x.street_id=street and x.owner_id<>person_id and x.published and not x.hidden
   and m.suspended_at is null and m.withdrawn_at is null order by pg_catalog.random() limit 1;
  insert into private.daily_icons values(person_id,street,today,i.id)
   on conflict(person_id,street_id) do update set day=excluded.day,icon_id=excluded.icon_id;
 end if;
 select * into contribution from private.street_icons x where x.owner_id=person_id and x.street_id=street
 and (x.published or x.hidden) and x.retired_at is null order by x.created_at desc limit 1;
 return pg_catalog.jsonb_build_object('contribution_path',case when not contribution.hidden then contribution.path end,
 'contribution_version',case when not contribution.hidden then private.utc(contribution.published_at) end,
 'today_path',case when not i.hidden then i.path end,'today_version',case when not i.hidden then private.utc(i.published_at) end,
 'next_shuffle_at',private.utc((today+1)::timestamp at time zone 'Asia/Tokyo'));
end $$;

create function private.profile_dispatch(person_id uuid, operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p private.profiles; i private.street_icons; new_id uuid; street uuid; name text; normalized text;
 checked_at timestamptz:=pg_catalog.clock_timestamp();
begin
 if operation='profile_get' then return private.profile_result(person_id); end if;
 if operation='profile_save' then
  if pg_catalog.jsonb_typeof(payload->'name') is distinct from 'string' then perform private.fail('invalid_input'); end if;
  name:=private.name_trim(payload->>'name'); normalized:=pg_catalog.normalize(name,'NFKC');
  if pg_catalog.char_length(name) not between (private.constants()->>'name_min')::int and (private.constants()->>'name_max')::int
   or private.name_invalid(name) or private.name_invalid(normalized) then perform private.fail('invalid_input'); end if;
  if private.content_blocked(name) then perform private.fail('content_blocked'); end if;
  begin
   insert into private.profiles(id,name,name_normalized) values(person_id,name,pg_catalog.lower(normalized))
   on conflict(id) do update set name=excluded.name,name_normalized=excluded.name_normalized;
  exception when unique_violation then perform private.fail('name_taken'); end;
  return private.profile_result(person_id);
 end if;
 if operation='profile_avatar_set' then
  if pg_catalog.jsonb_typeof(payload->'path') is distinct from 'string'
   or payload->>'path' !~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.jpg$' then perform private.fail('invalid_input'); end if;
  select * into p from private.profiles where id=person_id for update;
  if p.avatar_upload_path is null or payload->>'path'<>p.avatar_upload_path then perform private.fail('version_conflict'); end if;
  if not private.image_valid('avatars',p.avatar_upload_path) then perform private.fail('invalid_input'); end if;
  if p.avatar_path is not null then
   insert into private.retired_avatars values(p.avatar_path,person_id,p.avatar_version,checked_at);
  end if;
  update private.profiles set avatar_path=p.avatar_upload_path,avatar_version=checked_at,avatar_hidden=false,
   avatar_upload_path=person_id::text||'/'||pg_catalog.gen_random_uuid()::text||'.jpg' where id=person_id;
  return private.profile_result(person_id);
 end if;
 if operation='street_icon_get' then return private.icon_result(person_id); end if;
 if operation='street_icon_prepare' then
  select s.id into strict street from private.streets s join private.members m on m.review=s.review where m.id=person_id;
  new_id:=pg_catalog.gen_random_uuid();
  insert into private.street_icons(id,owner_id,street_id,path,created_at)
   values(new_id,person_id,street,person_id::text||'/'||new_id::text||'.jpg',checked_at) returning * into i;
  return pg_catalog.jsonb_build_object('id',i.id,'upload_path',i.path);
 end if;
 if pg_catalog.jsonb_typeof(payload->'id') is distinct from 'string'
  or payload->>'id' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then perform private.fail('invalid_input'); end if;
 select * into i from private.street_icons where id=(payload->>'id')::uuid and owner_id=person_id for update;
 if not found or checked_at>i.created_at+pg_catalog.make_interval(secs=>(private.constants()->>'icon_upload_seconds')::int)
 then perform private.fail('not_found'); end if;
 if not private.image_valid('street-icons',i.path) then perform private.fail('invalid_input'); end if;
 update private.street_icons set published=false,hidden=false,retired_at=checked_at
 where owner_id=person_id and street_id=i.street_id and id<>i.id and (published or hidden);
 update private.street_icons set published=true,published_at=checked_at,retired_at=null where id=i.id;
 return private.icon_result(person_id);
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
 if operation = 'invite_accept' and not (access->>'consented')::boolean then perform private.fail('membership_required'); end if;
 if operation = 'consent_decline' and access->>'status' <> 'unregistered' then perform private.fail('membership_required'); end if;
 if payload is null or jsonb_typeof(payload) <> 'object' or octet_length(payload::text) > (private.constants()->>'payload_bytes')::int
 then perform private.fail('invalid_input'); end if;
 if exists(select 1 from jsonb_object_keys(payload) k where not k = any(op.keys)) then perform private.fail('invalid_input'); end if;
 case operation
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


insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
select b,b,false,(private.constants()->>'image_max_bytes')::bigint,array['image/jpeg']
from pg_catalog.unnest(array['avatars','street-icons']) b;

create function private.image_session() returns uuid
language plpgsql stable security definer set search_path='' as $$
declare uid uuid:=auth.uid(); sid uuid;
begin
 begin sid:=(auth.jwt()->>'session_id')::uuid;
 exception when invalid_text_representation then return null; end;
 if exists(select 1 from auth.sessions where id=sid and user_id=uid and (not_after is null or not_after>pg_catalog.now()))
 then return uid; end if;
 return null;
end $$;
create function private.image_writable(bucket text, path text) returns boolean
language plpgsql security definer set search_path='' as $$
declare uid uuid:=private.image_session();
begin
 if uid is null then return false; end if;
 -- 公開と同じ人の書き込みを直列化し、公開済みパスへの上書きを防ぐ。
 perform 1 from auth.users where id=uid for update;
 if private.account_access(uid)->>'status' not in ('setup_required','active') then return false; end if;
 if bucket='avatars' then
  return exists(select 1 from private.profiles where id=uid and avatar_upload_path=path);
 elsif bucket='street-icons' then
  return exists(select 1 from private.street_icons i where i.owner_id=uid and i.path=path
   and not i.published and not i.hidden and i.retired_at is null
   and pg_catalog.clock_timestamp()<=i.created_at+pg_catalog.make_interval(secs=>(private.constants()->>'icon_upload_seconds')::int));
 end if;
 return false;
end $$;
create function private.image_readable(bucket text, path text) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare uid uuid:=private.image_session(); review boolean;
begin
 if uid is null or private.account_access(uid)->>'status'<>'active' then return false; end if;
 select m.review into review from private.members m where m.id=uid;
 if bucket='avatars' then
  return exists(select 1 from private.profiles p join private.members m on m.id=p.id
   where (p.id=uid and p.avatar_upload_path=path) or
    (p.avatar_path=path and not p.avatar_hidden and m.review=image_readable.review and m.suspended_at is null and m.withdrawn_at is null));
 elsif bucket='street-icons' then
  return exists(select 1 from private.street_icons i join private.members m on m.id=i.owner_id join private.streets s on s.id=i.street_id
   where i.path=path and ((i.published and not i.hidden and m.review=image_readable.review and s.review=image_readable.review
    and m.suspended_at is null and m.withdrawn_at is null)
   or (i.owner_id=uid and not i.published and not i.hidden and i.retired_at is null
    and pg_catalog.now()<=i.created_at+pg_catalog.make_interval(secs=>(private.constants()->>'icon_upload_seconds')::int))));
 end if;
 return false;
end $$;
-- SELECT のアップロード分岐は Storage が設定する操作名で限定する。
-- 初期設定中の upsert を通しても、GET や署名 URL から画像を読めるようにはしない。
create policy p06_image_select on storage.objects for select to authenticated using (
 (storage.allow_only_operation('object.get_authenticated') and private.image_readable(bucket_id,name))
 or (storage.allow_only_operation('object.upload') and private.image_writable(bucket_id,name))
);
create policy p06_image_insert on storage.objects for insert to authenticated
 with check (storage.allow_only_operation('object.upload') and private.image_writable(bucket_id,name));
create policy p06_image_update on storage.objects for update to authenticated
 using (storage.allow_only_operation('object.upload') and private.image_writable(bucket_id,name))
 with check (storage.allow_only_operation('object.upload') and private.image_writable(bucket_id,name));
revoke all on function private.image_writable(text,text),private.image_readable(text,text) from public,anon,authenticated;
grant execute on function private.image_writable(text,text),private.image_readable(text,text) to authenticated;
