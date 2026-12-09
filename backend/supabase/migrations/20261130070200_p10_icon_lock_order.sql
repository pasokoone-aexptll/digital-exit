-- P-10: 共通の門の順序を保ち、画像公開と気配のロック順をそろえる。
create or replace function private.operator_require(person_id uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 if private.account_access(person_id)->>'status'<>'active' then perform private.fail('membership_required'); end if;
 if not exists(select 1 from private.members where id=person_id and operator) then perform private.fail('operator_required'); end if;
 if exists(select 1 from private.members where id=person_id and review) then perform private.fail('not_found'); end if;
end $$;

create or replace function private.profile_dispatch(person_id uuid, operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p private.profiles; i private.street_icons; new_id uuid; street uuid; name text; normalized text;
 checked_at timestamptz:=pg_catalog.clock_timestamp();
begin
 if operation in ('street_icon_get','street_icon_prepare','street_icon_publish') then
  perform 1 from private.streets s where private.visible_domain(person_id,s.id) for update;
 end if;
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
  select s.id into strict street from private.streets s where private.visible_domain(person_id,s.id);
  new_id:=pg_catalog.gen_random_uuid();
  insert into private.street_icons(id,owner_id,street_id,path,created_at)
   values(new_id,person_id,street,person_id::text||'/'||new_id::text||'.jpg',checked_at) returning * into i;
  return pg_catalog.jsonb_build_object('id',i.id,'upload_path',i.path);
 end if;
 if pg_catalog.jsonb_typeof(payload->'id') is distinct from 'string'
  or payload->>'id' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then perform private.fail('invalid_input'); end if;
 select * into i from private.street_icons where id=(payload->>'id')::uuid and owner_id=person_id and private.visible_domain(person_id,street_id) for update;
 if not found or checked_at>i.created_at+pg_catalog.make_interval(secs=>(private.constants()->>'icon_upload_seconds')::int)
 then perform private.fail('not_found'); end if;
 if not private.image_valid('street-icons',i.path) then perform private.fail('invalid_input'); end if;
 update private.street_icons set published=false,hidden=false,retired_at=checked_at
 where owner_id=person_id and street_id=i.street_id and id<>i.id and (published or hidden);
 update private.street_icons set published=true,published_at=checked_at,retired_at=null where id=i.id;
 return private.icon_result(person_id);
end $$;
