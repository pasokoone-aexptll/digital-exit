-- P-11: 電信PIN・参加・お知らせの作成。
create or replace function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000,"command_lifetime_seconds":600,"command_rate_window_seconds":60,"command_rate_limit":120,"name_min":1,"name_max":10,"image_min_bytes":1,"image_max_bytes":2097152,"icon_upload_seconds":86400,"invite_days":7,"invite_weekly_limit":10,"invite_policy_max":1000,"operator_reason_min":1,"operator_reason_max":500,"sticker_name_min":1,"sticker_name_max":30,"sticker_id_length":16,"area_min_stickers":3,"area_min_square_meters":1,"attempt_seconds":120,"attempt_rate_seconds":60,"attempt_rate_limit":10,"visit_seconds":10800,"level_seconds":1800,"arrival_suppression_seconds":600,"observation_past_seconds":120,"observation_future_seconds":5,"presence_radius_m":20,"presence_cache_seconds":5,"presence_seconds":600,"presence_grid_m":10,"presence_grid_tolerance_m":0.001,"pin_body_min":1,"pin_body_max":500,"pin_durations_min":[15,30,60,180,360,720,1440],"pin_daily_limit":4,"pin_active_limit":2,"pin_recruit_limit":1,"pin_capacity_min":1,"pin_capacity_max":100,"notification_days":7}'::jsonb;
$$;
create or replace function private.operations() returns table(name text, audience text, blocked_when_inactive boolean, keys text[])
language sql immutable security definer set search_path = '' as $$
 values ('pin_list','active',true,array[]::text[]),('pin_get','active',true,array['id']),('time','login',false,array[]::text[]),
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

create table private.pins (
 id uuid primary key default pg_catalog.gen_random_uuid(),
 version bigint not null default 1,
 host_id uuid not null references private.members(id),
 street_id uuid not null references private.streets(id),
 body text not null, place jsonb not null, recruiting boolean not null,
 capacity integer check(capacity between (private.constants()->>'pin_capacity_min')::int and (private.constants()->>'pin_capacity_max')::int),
 created_at timestamptz not null default pg_catalog.clock_timestamp(), expires_at timestamptz not null,
 deleted_at timestamptz, deleted_reason text,
 check(recruiting or capacity is null)
);
create index on private.pins(host_id,created_at);
create index on private.pins(street_id,expires_at) where deleted_at is null;
create table private.pin_daily_counts (
 person_id uuid not null references private.members(id), day date not null, count integer not null check(count>=0), primary key(person_id,day)
);
create table private.attendances (
 id uuid primary key default pg_catalog.gen_random_uuid(), pin_id uuid not null references private.pins(id),
 person_id uuid not null references private.members(id), state text not null check(state in ('planned','arrived')),
 joined_at timestamptz not null default pg_catalog.clock_timestamp(), unique(pin_id,person_id)
);
create index on private.attendances(person_id);
create table private.notifications (
 id uuid primary key default pg_catalog.gen_random_uuid(), recipient_id uuid not null references private.members(id),
 kind text not null, pin_id uuid references private.pins(id), message_id uuid references private.messages(id),
 person_id uuid references private.members(id), created_at timestamptz not null default pg_catalog.clock_timestamp(), acknowledged_at timestamptz
);
create index on private.notifications(recipient_id,created_at);
create index on private.notifications(pin_id);
create index on private.notifications(message_id);
create index on private.notifications(person_id);
create unique index notifications_pending_pin_changed on private.notifications(recipient_id,pin_id) where kind='pin_changed' and acknowledged_at is null;
create table private.blocks (
 blocker_id uuid not null references private.members(id), blocked_id uuid not null references private.members(id),
 created_at timestamptz not null default pg_catalog.clock_timestamp(), primary key(blocker_id,blocked_id), check(blocker_id<>blocked_id)
);
create index on private.blocks(blocked_id);

create function private.blocked(a uuid,b uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from private.blocks where (blocker_id=a and blocked_id=b) or (blocker_id=b and blocked_id=a));
$$;
-- P-12 はこの1か所に Push の送り出しを足す。置換も新しいお知らせIDにする。
create function private.notification_create(recipient uuid, kind text, pin uuid default null, person uuid default null, message uuid default null) returns uuid
language plpgsql security definer set search_path='' as $$
declare result uuid;
begin
 if kind='pin_changed' then
  delete from private.notifications n where n.recipient_id=recipient and n.pin_id=pin and n.kind='pin_changed' and n.acknowledged_at is null;
 end if;
 insert into private.notifications(recipient_id,kind,pin_id,person_id,message_id)
 values(recipient,kind,pin,person,message) returning id into result;
 return result;
end $$;
create function private.pin_person(person uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select pg_catalog.jsonb_build_object('id',m.id,'name',p.name,'avatar_path',case when not p.avatar_hidden then p.avatar_path end,
 'avatar_version',case when not p.avatar_hidden then private.utc(p.avatar_version) end)
 from (select 1) seed left join private.members m on m.id=person and m.withdrawn_at is null left join private.profiles p on p.id=m.id;
$$;
create function private.pin_visible(viewer uuid,p private.pins) returns boolean
language sql stable security definer set search_path='' as $$
 select p.id is not null and p.deleted_at is null and p.expires_at>pg_catalog.statement_timestamp()
 and private.visible_domain(viewer,p.street_id,p.host_id) and not private.blocked(viewer,p.host_id);
$$;
create function private.pin_json(viewer uuid,p private.pins) returns jsonb
language sql stable security definer set search_path='' as $$
 select pg_catalog.jsonb_build_object('id',p.id,'version',p.version,'host',private.pin_person(p.host_id),'body',p.body,'place',p.place,
 'recruiting',p.recruiting,'capacity',p.capacity,'counts',pg_catalog.jsonb_build_object('arrived',count(*) filter(where a.state='arrived'),'planned',count(*) filter(where a.state='planned')),
 'arrived',coalesce(pg_catalog.jsonb_agg(private.pin_person(a.person_id) order by a.joined_at,a.id) filter(where a.state='arrived' and not private.blocked(viewer,a.person_id) and private.visible_domain(viewer,null,a.person_id)),'[]'),
 'planned',coalesce(pg_catalog.jsonb_agg(private.pin_person(a.person_id) order by a.joined_at,a.id) filter(where a.state='planned' and not private.blocked(viewer,a.person_id) and private.visible_domain(viewer,null,a.person_id)),'[]'),
 'my_state',case when p.host_id=viewer then 'host' else coalesce(max(a.state) filter(where a.person_id=viewer),'none') end,
 'created_at',private.utc(p.created_at),'expires_at',private.utc(p.expires_at)) from private.attendances a where a.pin_id=p.id;
$$;
create function private.pin_read(viewer uuid,operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p private.pins; answer jsonb; target uuid;
begin
 if operation='pin_list' then
  select coalesce(pg_catalog.jsonb_agg(private.pin_json(viewer,x) order by x.created_at desc,x.id),'[]') into answer from private.pins x where private.pin_visible(viewer,x);
  return pg_catalog.jsonb_build_object('pins',answer);
 end if;
 target:=private.input_uuid(payload,'id');
 select * into p from private.pins where id=target;
 if not coalesce(private.pin_visible(viewer,p),false) then perform private.fail('not_found'); end if;
 return private.pin_json(viewer,p);
end $$;
create function private.pin_result(viewer uuid,target uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p private.pins;
begin
 select * into p from private.pins where id=target;
 if not coalesce(private.pin_visible(viewer,p),false) then return pg_catalog.jsonb_build_object('id',target,'deleted',true); end if;
 return private.pin_json(viewer,p);
end $$;
create function private.pin_body(value jsonb) returns text
language plpgsql immutable security definer set search_path='' as $$
declare body text;
begin
 if pg_catalog.jsonb_typeof(value) is distinct from 'string' then perform private.fail('invalid_input'); end if;
 body:=private.name_trim(value#>>'{}');
 if pg_catalog.char_length(body) not between (private.constants()->>'pin_body_min')::int and (private.constants()->>'pin_body_max')::int
 or body ~ U&'[\0001-\0008\000B-\001F\007F-\009F]' then perform private.fail('invalid_input'); end if;
 if private.content_blocked(body) then perform private.fail('content_blocked'); end if;
 return body;
end $$;
create function private.pin_place(street uuid,value jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare area jsonb; vertices extensions.geometry[]; point extensions.geometry;
begin
 perform private.sticker_place(value);
 select area_xy into area from private.streets where id=street for share;
 if area is null then perform private.fail('invalid_input'); end if;
 select pg_catalog.array_agg(extensions.st_makepoint((p->>'x')::float8,(p->>'y')::float8) order by n) into vertices
 from pg_catalog.jsonb_array_elements(area) with ordinality a(p,n);
 point:=extensions.st_transform(extensions.st_makepoint((value->>'lon')::float8,(value->>'lat')::float8),private.geographic_projection(),private.street_projection());
 if not extensions.st_covers(extensions.st_makepolygon(extensions.st_makeline(vertices||vertices[1])),point) then perform private.fail('invalid_input'); end if;
 return value;
end $$;
-- 呼び出し側が PIN をロックしてから実行する。
create function private.pin_clear(target uuid,kind text) returns void
language plpgsql security definer set search_path='' as $$
declare a private.attendances;
begin
 for a in delete from private.attendances where pin_id=target returning * loop
  perform private.notification_create(a.person_id,kind,target);
 end loop;
end $$;
create function private.pin_expire() returns integer
language plpgsql security definer set search_path='' as $$
declare p private.pins; total integer:=0;
begin
 for p in select x.* from private.pins x where x.expires_at<=pg_catalog.statement_timestamp() and x.deleted_at is null
 and exists(select 1 from private.attendances a where a.pin_id=x.id) order by x.id for update of x loop
  perform private.pin_clear(p.id,'pin_ended'); total:=total+1;
 end loop;
 return total;
end $$;

create function private.pin_write(actor uuid,operation text,payload jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare p private.pins; previous private.pins; target uuid; street uuid; c jsonb:=private.constants(); allowed text[];
 duration bigint; cap bigint; t timestamptz; today date; current_state text; a private.attendances; changed boolean;
begin
 allowed:=case operation when 'pin_create' then array['body','duration_min','place','recruiting','capacity']
 when 'pin_edit' then array['id','version','body','place','recruiting','capacity'] when 'pin_delete' then array['id'] else array['id','action'] end;
 if pg_catalog.jsonb_typeof(payload) is distinct from 'object' or exists(select 1 from pg_catalog.jsonb_object_keys(payload) k where not k=any(allowed)) then perform private.fail('invalid_input'); end if;
 if operation<>'pin_create' then
  target:=private.input_uuid(payload,'id');
  select * into p from private.pins where id=target for update;
  if p.id is null or not private.visible_domain(actor,p.street_id,p.host_id) or private.blocked(actor,p.host_id)
   or (operation in ('pin_edit','pin_delete') and p.host_id<>actor) then perform private.fail('not_found'); end if;
  if operation<>'pin_delete' and not private.pin_visible(actor,p) then perform private.fail('not_found'); end if;
 end if;
 t:=pg_catalog.clock_timestamp(); today:=(t at time zone 'Asia/Tokyo')::date;
 if operation='pin_delete' then
  if p.deleted_at is null then
   perform private.pin_clear(p.id,'pin_deleted');
   update private.pins set deleted_at=t,deleted_reason='host' where id=p.id;
   update private.pin_daily_counts set count=count-1 where person_id=actor and day=(p.created_at at time zone 'Asia/Tokyo')::date;
  end if;
  return p.id;
 end if;
 if operation='pin_attend' then
  if not p.recruiting then perform private.fail('not_recruiting'); end if;
  if p.host_id=actor then perform private.fail('own_pin'); end if;
  if pg_catalog.jsonb_typeof(payload->'action') is distinct from 'string' or payload->>'action' not in ('join','cancel','arrive','leave') then perform private.fail('invalid_input'); end if;
  select state into current_state from private.attendances where pin_id=p.id and person_id=actor;
  if (payload->>'action'='join' and current_state='planned') or (payload->>'action'='arrive' and current_state='arrived')
   or (payload->>'action' in ('cancel','leave') and current_state is null) then return p.id; end if;
  case payload->>'action'
   when 'join' then
    if current_state is not null then perform private.fail('invalid_input'); end if;
    if p.capacity is not null and (select count(*)+1 from private.attendances where pin_id=p.id)>=p.capacity then perform private.fail('full'); end if;
    insert into private.attendances(pin_id,person_id,state,joined_at) values(p.id,actor,'planned',t);
    perform private.notification_create(p.host_id,'pin_joined',p.id,actor);
   when 'arrive' then
    if current_state is distinct from 'planned' then perform private.fail('invalid_input'); end if;
    update private.attendances set state='arrived' where pin_id=p.id and person_id=actor;
   else
    if current_state is distinct from (case payload->>'action' when 'cancel' then 'planned' else 'arrived' end) then perform private.fail('invalid_input'); end if;
    delete from private.attendances where pin_id=p.id and person_id=actor;
  end case;
  return p.id;
 end if;
 if private.account_access(actor)->>'restricted_until' is not null then perform private.fail('posting_restricted'); end if;
 previous:=p;
 if operation='pin_create' then
  select id into strict street from private.streets s where private.visible_domain(actor,s.id);
  p.host_id:=actor; p.street_id:=street;
  if not(payload ?& array['body','duration_min','place','recruiting']) then perform private.fail('invalid_input'); end if;
  duration:=private.input_integer(payload,'duration_min');
  if not (c->'pin_durations_min' @> pg_catalog.to_jsonb(duration)) then perform private.fail('invalid_input'); end if;
 else
  if private.input_integer(payload,'version')<>p.version then perform private.fail('version_conflict'); end if;
 end if;
 if payload ? 'body' then p.body:=private.pin_body(payload->'body'); end if;
 if payload ? 'place' then p.place:=private.pin_place(p.street_id,payload->'place'); end if;
 if payload ? 'recruiting' then
  if pg_catalog.jsonb_typeof(payload->'recruiting') is distinct from 'boolean' then perform private.fail('invalid_input'); end if;
  p.recruiting:=(payload->>'recruiting')::boolean;
 end if;
 if payload ? 'capacity' then
  if not p.recruiting then perform private.fail('invalid_input'); end if;
  if payload->'capacity'='null'::jsonb then p.capacity:=null;
  else cap:=private.input_integer(payload,'capacity');
   if cap not between (c->>'pin_capacity_min')::int and (c->>'pin_capacity_max')::int then perform private.fail('invalid_input'); end if;
   p.capacity:=cap;
  end if;
 end if;
 if not p.recruiting then p.capacity:=null; end if;
 -- 同じホストの操作は street_api の auth.users ロックで直列化済み。
 if operation='pin_create' then
  if coalesce((select count from private.pin_daily_counts where person_id=actor and day=today),0)>=(c->>'pin_daily_limit')::int then perform private.fail('daily_limit'); end if;
  if (select count(*) from private.pins where host_id=actor and deleted_at is null and expires_at>t)>=(c->>'pin_active_limit')::int then perform private.fail('active_limit'); end if;
 end if;
 if p.recruiting and not coalesce(previous.recruiting,false) and
 (select count(*) from private.pins where host_id=actor and recruiting and deleted_at is null and expires_at>t and id is distinct from p.id)>=(c->>'pin_recruit_limit')::int then perform private.fail('recruit_limit'); end if;
 if operation='pin_create' then
  insert into private.pins(host_id,street_id,body,place,recruiting,capacity,created_at,expires_at)
  values(actor,p.street_id,p.body,p.place,p.recruiting,p.capacity,t,t+duration*interval '1 minute') returning id into target;
  insert into private.pin_daily_counts values(actor,today,1) on conflict(person_id,day) do update set count=private.pin_daily_counts.count+1;
  return target;
 end if;
 update private.pins set body=p.body,place=p.place,recruiting=p.recruiting,capacity=p.capacity,version=version+1 where id=p.id;
 if previous.recruiting and not p.recruiting then perform private.pin_clear(p.id,'pin_ended');
 else
  if p.capacity is not null then
   for a in select * from private.attendances where pin_id=p.id order by joined_at,id offset (p.capacity-1) loop
    delete from private.attendances where id=a.id;
    perform private.notification_create(a.person_id,'pin_removed',p.id);
   end loop;
  end if;
  changed:=p.body is distinct from previous.body or p.place is distinct from previous.place or p.capacity is distinct from previous.capacity;
  if changed then
   for a in select * from private.attendances where pin_id=p.id loop perform private.notification_create(a.person_id,'pin_changed',p.id); end loop;
  end if;
 end if;
 return p.id;
end $$;

create function private.pin_create_execute(actor uuid,body jsonb) returns uuid
language sql security definer set search_path='' as $$ select private.pin_write(actor,'pin_create',body); $$;

create function private.pin_edit_execute(actor uuid,body jsonb) returns uuid
language sql security definer set search_path='' as $$ select private.pin_write(actor,'pin_edit',body); $$;

create function private.pin_delete_execute(actor uuid,body jsonb) returns uuid
language sql security definer set search_path='' as $$ select private.pin_write(actor,'pin_delete',body); $$;

create function private.pin_attend_execute(actor uuid,body jsonb) returns uuid
language sql security definer set search_path='' as $$ select private.pin_write(actor,'pin_attend',body); $$;

create or replace function private.command_handlers()
returns table(kind text, execute_function regproc, result_function regproc)
language sql immutable security definer set search_path='' as $$
 select k,case k when 'invite_create' then 'private.invite_execute'::regproc when 'sticker_create' then 'private.sticker_execute'::regproc
 when 'pin_create' then 'private.pin_create_execute'::regproc
 when 'pin_edit' then 'private.pin_edit_execute'::regproc
 when 'pin_delete' then 'private.pin_delete_execute'::regproc
 when 'pin_attend' then 'private.pin_attend_execute'::regproc
 end,
 case when k like 'pin_%' then 'private.pin_result'::regproc when k='invite_create' then 'private.invite_result'::regproc when k='sticker_create' then 'private.sticker_result'::regproc end
 from pg_catalog.unnest(array['invite_create','chat_send','pin_create','pin_edit','pin_delete','pin_attend','sticker_create']) k;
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
alter table private.pins enable row level security;
revoke all on private.pins from public,anon,authenticated;
alter table private.pin_daily_counts enable row level security;
revoke all on private.pin_daily_counts from public,anon,authenticated;
alter table private.attendances enable row level security;
revoke all on private.attendances from public,anon,authenticated;
alter table private.notifications enable row level security;
revoke all on private.notifications from public,anon,authenticated;
alter table private.blocks enable row level security;
revoke all on private.blocks from public,anon,authenticated;
revoke all on function private.blocked(uuid,uuid) from public,anon,authenticated;
revoke all on function private.notification_create(uuid,text,uuid,uuid,uuid) from public,anon,authenticated;
revoke all on function private.pin_person(uuid) from public,anon,authenticated;
revoke all on function private.pin_visible(uuid,private.pins) from public,anon,authenticated;
revoke all on function private.pin_json(uuid,private.pins) from public,anon,authenticated;
revoke all on function private.pin_read(uuid,text,jsonb) from public,anon,authenticated;
revoke all on function private.pin_result(uuid,uuid) from public,anon,authenticated;
revoke all on function private.pin_body(jsonb) from public,anon,authenticated;
revoke all on function private.pin_place(uuid,jsonb) from public,anon,authenticated;
revoke all on function private.pin_clear(uuid,text) from public,anon,authenticated;
revoke all on function private.pin_expire() from public,anon,authenticated;
revoke all on function private.pin_write(uuid,text,jsonb) from public,anon,authenticated;
revoke all on function private.pin_create_execute(uuid,jsonb) from public,anon,authenticated;
revoke all on function private.pin_edit_execute(uuid,jsonb) from public,anon,authenticated;
revoke all on function private.pin_delete_execute(uuid,jsonb) from public,anon,authenticated;
revoke all on function private.pin_attend_execute(uuid,jsonb) from public,anon,authenticated;
