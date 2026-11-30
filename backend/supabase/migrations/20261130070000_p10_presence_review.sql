-- P-10: 気配のまとめと審査領域の共通判定。
create function private.visible_domain(viewer uuid, street uuid default null, person uuid default null) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from private.members m where m.id=$1
 and ($2 is null or exists(select 1 from private.streets s where s.id=$2 and s.review=m.review))
 and ($3 is null or exists(select 1 from private.members target where target.id=$3 and target.review=m.review)));
$$;


create or replace function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000,"command_lifetime_seconds":600,"command_rate_window_seconds":60,"command_rate_limit":120,"name_min":1,"name_max":10,"image_min_bytes":1,"image_max_bytes":2097152,"icon_upload_seconds":86400,"invite_days":7,"invite_weekly_limit":10,"invite_policy_max":1000,"operator_reason_min":1,"operator_reason_max":500,"sticker_name_min":1,"sticker_name_max":30,"sticker_id_length":16,"area_min_stickers":3,"area_min_square_meters":1,"attempt_seconds":120,"attempt_rate_seconds":60,"attempt_rate_limit":10,"visit_seconds":10800,"level_seconds":1800,"arrival_suppression_seconds":600,"observation_past_seconds":120,"observation_future_seconds":5,"presence_radius_m":20,"presence_cache_seconds":5,"presence_seconds":600,"presence_grid_m":10,"presence_grid_tolerance_m":0.001}'::jsonb;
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

alter table private.checkin_attempts alter column sticker_id drop not null;
alter table private.checkin_attempts add column street_id uuid references private.streets(id);
update private.checkin_attempts a set street_id=s.street_id from private.stickers s where s.id=a.sticker_id;
alter table private.checkin_attempts alter column street_id set not null;
create index on private.checkin_attempts(street_id);


create or replace function private.visit_dispatch(person_id uuid, operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
<<dispatch>>
declare sid uuid:=(auth.jwt()->>'session_id')::uuid; m private.members; v private.visits; a private.checkin_attempts;
 s private.stickers; street private.streets; id uuid; reply jsonb; verdict text; entered boolean; total bigint; previous timestamptz;
 c jsonb:=private.constants(); t timestamptz:=pg_catalog.statement_timestamp(); ghost boolean; mode bigint;
begin
 select * into m from private.members where members.id=person_id;
 v:=private.visit_current(person_id);
 -- 期限切れを読み取りで明示し、書き込みでも再開させない。清掃は P-16。
 if operation='visit_get' then return private.visit_status(person_id,sid); end if;
 if operation='presence_mode_set' then
  if v.state='active' and v.expires_at>t and v.writer_session<>sid then perform private.fail('wrong_writer'); end if;
  id:=private.input_uuid(payload,'request_id');
  select r.result into reply from private.presence_mode_requests r where r.person_id=visit_dispatch.person_id and request_id=id;
  if found then return reply; end if;
  mode:=private.input_integer(payload,'mode_version');
  if pg_catalog.jsonb_typeof(payload->'ghost') is distinct from 'boolean' then perform private.fail('invalid_input'); end if;
  ghost:=(payload->>'ghost')::boolean;
  if mode<>m.mode_version then perform private.fail('version_conflict'); end if;
  if v.state='active' and v.expires_at>t and not ghost then
   perform private.visit_observation(v,payload,sid,true);
  elsif payload ?| array['visit_id','seq','area_version','observed_at','accuracy_m','verdict','point'] then
   if v.id is not null and (v.state<>'active' or v.expires_at<=t) then perform private.fail('inactive_visit'); end if;
   perform private.fail('invalid_input');
  end if;
  update private.members set ghost_preference=ghost,mode_version=members.mode_version+1 where members.id=person_id;
  if v.state='active' and v.expires_at>t then
   update private.visits set ghost=dispatch.ghost,mode_version=m.mode_version+1 where visits.id=v.id;
  end if;
  if ghost then delete from private.presence where presence.person_id=visit_dispatch.person_id; end if;
  reply:=private.visit_status(person_id,sid);
  insert into private.presence_mode_requests values(person_id,id,reply);
  return reply;
 end if;
 if operation in ('visit_observe','visit_end') then
  id:=private.input_uuid(payload,'visit_id');
  select * into v from private.visits where visits.id=dispatch.id and visits.person_id=visit_dispatch.person_id;
  if operation='visit_observe' then
   verdict:=private.visit_observation(v,payload,sid);
   select * into v from private.visits where visits.id=dispatch.id;
   return pg_catalog.jsonb_build_object('result',verdict,'visit',private.visit_json(v,sid));
  end if;
  if payload->>'reason' is null or payload->>'reason' not in ('manual','logout','outside') then perform private.fail('invalid_input'); end if;
  if v.id is null then return '{"ended":true}'::jsonb; end if;
  if v.writer_session<>sid then perform private.fail('wrong_writer'); end if;
  perform private.visit_finish(v.id,case when v.expires_at<=t then 'expired' else payload->>'reason' end);
  select * into v from private.visits where visits.id=dispatch.id;
  return pg_catalog.jsonb_build_object('ended',true,'visit',private.visit_json(v,sid));
 end if;
 if operation in ('checkin_prepare','checkin_prepare_review') then
  if operation='checkin_prepare_review' and not m.review then perform private.fail('membership_required'); end if;
  if operation='checkin_prepare' then
  if pg_catalog.jsonb_typeof(payload->'sticker_id') is distinct from 'string'
   or payload->>'sticker_id' !~ ('^DX1-[0-9A-Z]{'||(c->>'sticker_id_length')||'}$') then perform private.fail('invalid_input'); end if;
  end if;
  select st.* into street from private.streets st where private.visible_domain(person_id,st.id) for share;
  if operation='checkin_prepare' then
  if exists(select 1 from private.stickers sk where sk.sticker_id=payload->>'sticker_id' and not private.visible_domain(person_id,sk.street_id)) then perform private.fail('not_found'); end if;
  select * into s from private.stickers where sticker_id=payload->>'sticker_id' and street_id=street.id;
  if s.id is null or s.state<>'published' then perform private.fail('inactive_sticker'); end if;
  end if;
  if street.area_version is null or street.area_lat_lon is null then perform private.fail('area_unpublished'); end if;
  if (select count(*) from private.checkin_attempts ca where ca.person_id=visit_dispatch.person_id
   and created_at>t-(c->>'attempt_rate_seconds')::int*interval '1 second') >= (c->>'attempt_rate_limit')::int then perform private.fail('rate_limited'); end if;
  if v.state='active' and v.expires_at<=t then
   perform private.visit_finish(v.id,'expired');
   select * into m from private.members where members.id=person_id;
  end if;
  insert into private.checkin_attempts(person_id,session_id,sticker_id,street_id,created_at,accept_until,visit_version)
   values(person_id,sid,s.id,street.id,t,t+(c->>'attempt_seconds')::int*interval '1 second',m.visit_version) returning * into a;
  return pg_catalog.jsonb_build_object('attempt_id',a.id,'accept_until',private.utc(a.accept_until),'sticker_name',case when operation='checkin_prepare_review' then 'review' else s.name end);
 end if;
 id:=private.input_uuid(payload,'attempt_id');
 select * into a from private.checkin_attempts ca where ca.id=dispatch.id and ca.person_id=visit_dispatch.person_id and session_id=sid;
 if not found or not private.visible_domain(person_id,a.street_id) then perform private.fail('not_found'); end if;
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
 select st.* into street from private.streets st where st.id=a.street_id for share;
 select * into s from private.stickers where stickers.id=a.sticker_id;
 if a.sticker_id is not null and s.state<>'published' then perform private.fail('inactive_sticker'); end if;
 entered:=v.id is null or v.state<>'active' or v.street_id<>street.id;
 if entered then
  if v.state='active' then perform private.visit_finish(v.id,'other_street'); end if;
  select max(entered_at) into previous from private.visits where visits.person_id=visit_dispatch.person_id and street_id=street.id;
  insert into private.visits(person_id,street_id,writer_session,expires_at,ghost,mode_version,entered_at)
   values(person_id,street.id,sid,t+(c->>'visit_seconds')::int*interval '1 second',m.ghost_preference,m.mode_version,t) returning * into v;
  update private.members set latest_visit_id=v.id,visit_version=members.visit_version+1 where members.id=person_id;
  insert into private.visit_counts(person_id,street_id,count) values(person_id,street.id,1)
   on conflict on constraint visit_counts_pkey do update set count=private.visit_counts.count+1;
  if not v.ghost and (previous is null or t-previous>(c->>'arrival_suppression_seconds')::int*interval '1 second') then
   insert into private.messages(street_id,author_id,kind,created_at) values(street.id,person_id,'arrival',t);
  end if;
 else
  update private.visits set writer_session=sid where visits.id=v.id returning * into v;
 end if;
 select count into total from private.visit_counts vc where vc.person_id=visit_dispatch.person_id and street_id=street.id;
 reply:=pg_catalog.jsonb_build_object('visit',private.visit_json(v,sid),'entered',entered,'visit_count',total);
 update private.checkin_attempts set state='succeeded',result=reply,visit_id=v.id,entered=dispatch.entered where checkin_attempts.id=a.id;
 return reply;
end $$;

create or replace function private.icon_result(person_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare street uuid; today date; checked_at timestamptz:=pg_catalog.clock_timestamp();
 d private.daily_icons; i private.street_icons; contribution private.street_icons; choose boolean;
begin
 select s.id into strict street from private.streets s where private.visible_domain(person_id,s.id);
 perform 1 from private.streets where id=street for update;
 today := (checked_at at time zone 'Asia/Tokyo')::date;
 select * into d from private.daily_icons where daily_icons.person_id=icon_result.person_id and street_id=street for update;
 choose := not found or d.day<>today;
 if not choose and d.icon_id is not null then
  select * into i from private.street_icons where id=d.icon_id;
  -- 運営が止めた版は、その日は再抽選しない。
  if not i.hidden then
   choose := not private.visible_domain(person_id,i.street_id,i.owner_id) or not i.published or exists(select 1 from private.members m where m.id=i.owner_id and (m.suspended_at is not null or m.withdrawn_at is not null));
  end if;
 end if;
 if choose then
  select x.* into i from private.street_icons x join private.members m on m.id=x.owner_id
   where x.street_id=street and private.visible_domain(person_id,x.street_id,x.owner_id) and x.owner_id<>person_id and x.published and not x.hidden
   and m.suspended_at is null and m.withdrawn_at is null order by pg_catalog.random() limit 1;
  insert into private.daily_icons values(person_id,street,today,i.id)
   on conflict on constraint daily_icons_pkey do update set day=excluded.day,icon_id=excluded.icon_id;
 end if;
 select * into contribution from private.street_icons x where x.owner_id=person_id and x.street_id=street
 and (x.published or x.hidden) and x.retired_at is null order by x.created_at desc limit 1;
 return pg_catalog.jsonb_build_object('contribution_path',case when not contribution.hidden then contribution.path end,
 'contribution_version',case when not contribution.hidden then private.utc(contribution.published_at) end,
 'today_path',case when not i.hidden then i.path end,'today_version',case when not i.hidden then private.utc(i.published_at) end,
 'next_shuffle_at',private.utc((today+1)::timestamp at time zone 'Asia/Tokyo'));
end $$;

create or replace function private.street_dispatch(person_id uuid, operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare street private.streets; s private.stickers; reason text; area jsonb; result jsonb; new_id uuid;
begin
 if operation='street_get' then
  select t.* into strict street from private.streets t where private.visible_domain(person_id,t.id);
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('name',name,'lat',published_place->'lat','lon',published_place->'lon') order by id),'[]'::jsonb)
   into result from private.stickers where street_id=street.id and published_place is not null;
  return pg_catalog.jsonb_build_object('id',street.id,'name',street.name,'area_version',street.area_version,'area',street.area_lat_lon,'stickers',result,'my_visit_count',0);
 end if;
 perform private.operator_require(person_id);
 -- すべてのステッカー変更・公開を街の行で直列化。仮表示も同じスナップショットで作る。
 select * into strict street from private.streets where not review and private.visible_domain(person_id,id) for update;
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

create or replace function private.image_readable(bucket text, path text) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare uid uuid:=private.image_session(); viewer_review boolean;
begin
 if uid is null or private.account_access(uid)->>'status'<>'active' then return false; end if;
 select m.review into viewer_review from private.members m where m.id=uid;
 if bucket='avatars' then
  return exists(select 1 from private.profiles p join private.members m on m.id=p.id
   where (p.id=uid and p.avatar_upload_path=path) or
    (p.avatar_path=path and not p.avatar_hidden and private.visible_domain(uid,null,m.id) and m.suspended_at is null and m.withdrawn_at is null));
 elsif bucket='street-icons' then
  return exists(select 1 from private.street_icons i join private.members m on m.id=i.owner_id join private.streets s on s.id=i.street_id
   where i.path=image_readable.path and ((i.published and not i.hidden and private.visible_domain(uid,s.id,m.id)
    and m.suspended_at is null and m.withdrawn_at is null)
   or (i.owner_id=uid and not i.published and not i.hidden and i.retired_at is null
    and pg_catalog.now()<=i.created_at+pg_catalog.make_interval(secs=>(private.constants()->>'icon_upload_seconds')::int))));
 end if;
 return false;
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

-- 保存するのは内部だけのまとめ。公開応答は毎回、期限と画像を確かめて組み立てる。
create table private.presence_cache (
 street_id uuid primary key references private.streets(id),
 built_at timestamptz not null,
 image_state jsonb not null,
 groups jsonb not null
);
alter table private.presence_cache enable row level security;
revoke all on private.presence_cache from public,anon,authenticated;

create function private.presence_center(points jsonb, area jsonb) returns jsonb
language plpgsql immutable security definer set search_path='' as $$
declare center extensions.geometry; polygon extensions.geometry; vertices extensions.geometry[]; ll extensions.geometry;
begin
 select extensions.st_makepoint(avg((p->>'x')::float8),avg((p->>'y')::float8)) into center
 from pg_catalog.jsonb_array_elements(points) p;
 select pg_catalog.array_agg(extensions.st_makepoint((p->>'x')::float8,(p->>'y')::float8) order by n)
 into vertices from pg_catalog.jsonb_array_elements(area) with ordinality a(p,n);
 polygon:=extensions.st_makepolygon(extensions.st_makeline(vertices||vertices[1]));
 if not extensions.st_covers(polygon,center) then center:=extensions.st_closestpoint(polygon,center); end if;
 ll:=extensions.st_transform(center,private.street_projection(),private.geographic_projection());
 return pg_catalog.jsonb_build_object('lat',extensions.st_y(ll),'lon',extensions.st_x(ll));
end $$;

create function private.presence_get(viewer uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare street private.streets; cached private.presence_cache; images jsonb; pending jsonb; groups jsonb:='[]';
 seed jsonb; batch jsonb; group_row jsonb; member_row jsonb; members jsonb; points jsonb;
 icon jsonb; icon_id uuid; answer jsonb:='[]'; total bigint;
 t timestamptz:=pg_catalog.statement_timestamp(); c jsonb:=private.constants();
begin
 -- 同じ街のまとめと日ごとの割り当てを直列化。auth.users の他人の行はロックしない。
 select s.* into strict street from private.streets s where private.visible_domain(viewer,s.id) for update;
 select count(*) into total from private.visits v
 where v.street_id=street.id and v.state='active' and v.expires_at>t and private.visible_domain(viewer,v.street_id,v.person_id);
 select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_array(i.id,i.published,i.hidden,i.path,i.published_at,m.suspended_at,m.withdrawn_at,m.review) order by i.id),'[]')
 into images from private.street_icons i join private.members m on m.id=i.owner_id where i.street_id=street.id;
 select * into cached from private.presence_cache where street_id=street.id;
 if cached.street_id is null or cached.built_at+(c->>'presence_cache_seconds')::int*interval '1 second'<=t
 or cached.image_state<>images
 or exists(
  select 1 from pg_catalog.jsonb_array_elements(cached.groups) g cross join lateral pg_catalog.jsonb_array_elements(g) e
  where not exists(select 1 from private.visits v join private.presence p on p.visit_id=v.id
   where v.id=(e->>'visit_id')::uuid and v.state='active' and not v.ghost
   and private.visible_domain(viewer,v.street_id,v.person_id))) then
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('person_id',p.person_id,'visit_id',v.id,'point',p.point,'received_at',p.received_at)),'[]')
  into pending from private.presence p join private.visits v on v.id=p.visit_id
  where v.street_id=street.id and v.state='active' and v.expires_at>t and not v.ghost and p.expires_at>t
   and private.visible_domain(viewer,v.street_id,v.person_id);
  while pg_catalog.jsonb_array_length(pending)>0 loop
   select a into seed from pg_catalog.jsonb_array_elements(pending) a
   order by (select count(*) from pg_catalog.jsonb_array_elements(pending) b
    where ((a->'point'->>'x')::float8-(b->'point'->>'x')::float8)^2+((a->'point'->>'y')::float8-(b->'point'->>'y')::float8)^2 <= (c->>'presence_radius_m')::float8^2) desc,
    (a->>'received_at')::timestamptz desc,(a->>'visit_id')::uuid limit 1;
   select pg_catalog.jsonb_agg(b) into batch from pg_catalog.jsonb_array_elements(pending) b
   where ((seed->'point'->>'x')::float8-(b->'point'->>'x')::float8)^2+((seed->'point'->>'y')::float8-(b->'point'->>'y')::float8)^2 <= (c->>'presence_radius_m')::float8^2;
   groups:=groups||pg_catalog.jsonb_build_array(batch);
   select coalesce(pg_catalog.jsonb_agg(b),'[]') into pending from pg_catalog.jsonb_array_elements(pending) b
   where not batch @> pg_catalog.jsonb_build_array(b);
  end loop;
  insert into private.presence_cache values(street.id,t,images,groups)
  on conflict(street_id) do update set built_at=excluded.built_at,image_state=excluded.image_state,groups=excluded.groups;
 else groups:=cached.groups;
 end if;
 for group_row in select g from pg_catalog.jsonb_array_elements(groups) g loop
  members:='[]'; points:='[]';
  for member_row in
   select e||pg_catalog.jsonb_build_object('expires_at',private.utc(p.expires_at))
   from pg_catalog.jsonb_array_elements(group_row) e join private.presence p on p.visit_id=(e->>'visit_id')::uuid
    join private.visits v on v.id=p.visit_id
   where p.expires_at>t and v.expires_at>t and v.state='active' and not v.ghost
    and private.visible_domain(viewer,v.street_id,v.person_id)
   order by pg_catalog.random()
  loop
   icon:=private.icon_result((member_row->>'person_id')::uuid);
   select d.icon_id into icon_id from private.daily_icons d where d.person_id=(member_row->>'person_id')::uuid and d.street_id=street.id;
   members:=members||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
    'icon_id',case when icon->>'today_path' is not null then icon_id end,
    'icon_path',icon->'today_path','icon_version',icon->'today_version','expires_at',member_row->'expires_at'));
   points:=points||pg_catalog.jsonb_build_array(member_row->'point');
  end loop;
  if pg_catalog.jsonb_array_length(members)>0 then
   answer:=answer||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('center',private.presence_center(points,street.area_xy),'members',members));
  end if;
 end loop;
 return pg_catalog.jsonb_build_object('count',total,'groups',answer);
end $$;
revoke all on function private.visible_domain(uuid,uuid,uuid),private.presence_center(jsonb,jsonb),private.presence_get(uuid) from public,anon,authenticated;

create function private.presence_invalidate() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if tg_table_name='visits' then
  if old.state is distinct from new.state or old.ghost is distinct from new.ghost then
   delete from private.presence_cache where street_id=old.street_id;
  end if;
 elsif tg_table_name='street_icons' then
  delete from private.presence_cache where street_id=old.street_id;
 end if;
 return new;
end $$;
create trigger presence_visit_changed after update of state,ghost on private.visits
 for each row execute function private.presence_invalidate();
create trigger presence_image_changed after update of published,hidden,path on private.street_icons
 for each row execute function private.presence_invalidate();
revoke all on function private.presence_invalidate() from public,anon,authenticated;
