-- P-06 の差し替えは hidden を解除するため、旧版の公開停止を別の列に残す。
alter table private.street_icons add column retired_hidden boolean not null default false;
update private.street_icons set retired_hidden=true where hidden and retired_at is not null;
create function private.retired_icon_hidden() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if old.hidden and new.retired_at is not null then new.retired_hidden:=true; end if;
 return new;
end $$;
create trigger p14_retired_icon_hidden before update on private.street_icons
 for each row execute function private.retired_icon_hidden();
revoke all on function private.retired_icon_hidden() from public,anon,authenticated;

create or replace function private.report_create(actor uuid,payload jsonb) returns jsonb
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
  if not icon.hidden and not icon.retired_hidden and icon.published_at is not null and private.utc(icon.published_at)=ver then path:=icon.path; end if;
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

