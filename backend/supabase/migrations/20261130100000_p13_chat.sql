-- P-13: チャットとメンション。
create or replace function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000,"command_lifetime_seconds":600,"command_rate_window_seconds":60,"command_rate_limit":120,"name_min":1,"name_max":10,"image_min_bytes":1,"image_max_bytes":2097152,"icon_upload_seconds":86400,"invite_days":7,"invite_weekly_limit":10,"invite_policy_max":1000,"operator_reason_min":1,"operator_reason_max":500,"sticker_name_min":1,"sticker_name_max":30,"sticker_id_length":16,"area_min_stickers":3,"area_min_square_meters":1,"attempt_seconds":120,"attempt_rate_seconds":60,"attempt_rate_limit":10,"visit_seconds":10800,"level_seconds":1800,"arrival_suppression_seconds":600,"observation_past_seconds":120,"observation_future_seconds":5,"presence_radius_m":20,"presence_cache_seconds":5,"presence_seconds":600,"presence_grid_m":10,"presence_grid_tolerance_m":0.001,"pin_body_min":1,"pin_body_max":500,"pin_durations_min":[15,30,60,180,360,720,1440],"pin_daily_limit":4,"pin_active_limit":2,"pin_recruit_limit":1,"pin_capacity_min":1,"pin_capacity_max":100,"notification_days":7,"message_hours":72,"chat_body_min":1,"chat_body_max":500,"chat_short_seconds":10,"chat_short_limit":5,"chat_long_seconds":60,"chat_long_limit":20,"mention_limit":5,"mention_interval_seconds":300,"chat_page_size":50,"chat_levels_limit":100,"member_search_limit":20}'::jsonb;
$$;
create or replace function private.operations() returns table(name text, audience text, blocked_when_inactive boolean, keys text[])
language sql immutable security definer set search_path = '' as $$
 values ('chat_list','active',true,array['before']),('chat_levels','active',true,array['author_ids']),('chat_delete','active',true,array['id']),('member_search','active',true,array['query','for']),('notification_list','active',true,array[]::text[]),('notification_ack','active',true,array['id']),('pin_list','active',true,array[]::text[]),('pin_get','active',true,array['id']),('time','login',false,array[]::text[]),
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


alter table private.messages drop constraint messages_kind_check,
 add constraint messages_kind_check check(kind in ('post','arrival')),
 add column body text,
 add column mentions jsonb not null default '[]',
 add constraint messages_body_check check((kind='arrival' and body is null) or (kind='post' and body is not null));
create index messages_author_recent on private.messages(author_id,created_at desc) where kind='post';
create index messages_chat_page on private.messages(street_id,created_at desc,id desc) where deleted_at is null;
-- 了解やお知らせの削除で通知間隔がリセットされないよう、組ごとの時刻を持つ。
create table private.mention_notices (
 sender_id uuid not null references private.members(id),
 recipient_id uuid not null references private.members(id),
 notified_at timestamptz not null,
 primary key(sender_id,recipient_id)
);
create index on private.mention_notices(recipient_id);
alter table private.mention_notices enable row level security;
revoke all on private.mention_notices from public,anon,authenticated;

create function private.chat_visible(viewer uuid,m private.messages) returns boolean
language sql volatile security definer set search_path='' as $$
 select m.id is not null and m.deleted_at is null
 and m.created_at>pg_catalog.clock_timestamp()-pg_catalog.make_interval(hours=>(private.constants()->>'message_hours')::int)
 and private.visible_domain(viewer,m.street_id,m.author_id) and not private.blocked(viewer,m.author_id);
$$;
create function private.chat_level(person uuid) returns timestamptz
language sql volatile security definer set search_path='' as $$
 select v.entered_at from private.visit_current(person) v where v.state='active' and not v.ghost and v.expires_at>pg_catalog.clock_timestamp();
$$;
create function private.chat_json(viewer uuid,m private.messages) returns jsonb
language sql volatile security definer set search_path='' as $$
 select pg_catalog.jsonb_build_object('id',m.id,'kind',m.kind,'author',private.pin_person(m.author_id),
 'level_since',private.utc(private.chat_level(m.author_id)),'body',m.body,
 'mentions',coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('person',private.pin_person((x->>'id')::uuid),'name_at_send',x->'name_at_send') order by n)
 from pg_catalog.jsonb_array_elements(m.mentions) with ordinality a(x,n)),'[]'::jsonb),
 'mine',m.author_id=viewer,'created_at',private.utc(m.created_at));
$$;
create function private.chat_result(viewer uuid,target uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare m private.messages;
begin
 select * into m from private.messages where id=target;
 if not coalesce(private.chat_visible(viewer,m),false) then return pg_catalog.jsonb_build_object('id',target,'deleted',true); end if;
 return private.chat_json(viewer,m);
end $$;
create function private.chat_body(value jsonb) returns text
language plpgsql volatile security definer set search_path='' as $$
declare body text;
begin
 if pg_catalog.jsonb_typeof(value) is distinct from 'string' then perform private.fail('invalid_input'); end if;
 body:=value#>>'{}';
 if body ~ U&'[\0001-\0008\000B-\001F\007F-\009F]' then perform private.fail('invalid_input'); end if;
 body:=private.name_trim(body);
 if pg_catalog.char_length(body) not between (private.constants()->>'chat_body_min')::int and (private.constants()->>'chat_body_max')::int then perform private.fail('invalid_input'); end if;
 if private.content_blocked(body) then perform private.fail('content_blocked'); end if;
 return body;
end $$;
create function private.chat_send_execute(actor uuid,payload jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare body text; ids uuid[]:='{}'; target uuid; item jsonb; name text; snapshots jsonb:='[]';
 result uuid; street uuid; t timestamptz; c jsonb:=private.constants(); tail text; matched boolean;
begin
 -- 入口と同じロック。複数端末でも回数と組ごとの通知時刻を直列化する。
 perform 1 from auth.users where id=actor for update;
 if private.account_access(actor)->>'restricted_until' is not null then perform private.fail('posting_restricted'); end if;
 if pg_catalog.jsonb_typeof(payload) is distinct from 'object' or not(payload ?& array['body','mentions'])
 or exists(select 1 from pg_catalog.jsonb_object_keys(payload) k where k not in ('body','mentions')) then perform private.fail('invalid_input'); end if;
 body:=private.chat_body(payload->'body');
 if pg_catalog.jsonb_typeof(payload->'mentions') is distinct from 'array' then perform private.fail('invalid_input'); end if;
 if pg_catalog.jsonb_array_length(payload->'mentions')>(c->>'mention_limit')::int then perform private.fail('invalid_input'); end if;
 for item in select pg_catalog.jsonb_array_elements(payload->'mentions') loop
  target:=private.input_uuid(pg_catalog.jsonb_build_object('id',item),'id');
  if target=actor or target=any(ids) or not private.visible_domain(actor,null,target) or private.blocked(actor,target)
   or private.account_access(target)->>'status'<>'active' then perform private.fail('invalid_input'); end if;
  select p.name into name from private.profiles p where id=target;
  -- 正規表現として名前を解釈せず、保存した文字列そのものを照合する。
  matched:=false;
  for tail in select pg_catalog.substr(body,n+pg_catalog.char_length(name)+1)
   from pg_catalog.generate_series(1,pg_catalog.char_length(body)) n
   where pg_catalog.substr(body,n,pg_catalog.char_length(name)+1)='@'||name loop
   if tail='' or private.name_trim(pg_catalog.left(tail,1))='' then matched:=true; exit; end if;
  end loop;
  if not matched then perform private.fail('invalid_input'); end if;
  ids:=pg_catalog.array_append(ids,target);
  snapshots:=snapshots||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('id',target,'name_at_send',name));
 end loop;
 t:=pg_catalog.clock_timestamp();
 if (select count(*) from private.messages where author_id=actor and kind='post' and created_at>t-pg_catalog.make_interval(secs=>(c->>'chat_short_seconds')::int))>=(c->>'chat_short_limit')::int
 or (select count(*) from private.messages where author_id=actor and kind='post' and created_at>t-pg_catalog.make_interval(secs=>(c->>'chat_long_seconds')::int))>=(c->>'chat_long_limit')::int then perform private.fail('rate_limited'); end if;
 select s.id into strict street from private.streets s where private.visible_domain(actor,s.id);
 insert into private.messages(street_id,author_id,kind,body,mentions,created_at) values(street,actor,'post',body,snapshots,t) returning id into result;
 foreach target in array ids loop
  if not exists(select 1 from private.mention_notices n where n.sender_id=actor and n.recipient_id=target
   and n.notified_at>t-pg_catalog.make_interval(secs=>(c->>'mention_interval_seconds')::int)) then
   if private.notification_create(target,'mention',null,actor,result) is not null then
    insert into private.mention_notices values(actor,target,t) on conflict(sender_id,recipient_id) do update set notified_at=excluded.notified_at;
   end if;
  end if;
 end loop;
 return result;
end $$;

create function private.chat_dispatch(viewer uuid,operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare target uuid; cursor_id uuid; cursor_time timestamptz; answer jsonb; c jsonb:=private.constants();
 ids uuid[]:='{}'; item jsonb; q text; purpose text; page_size int:=(c->>'chat_page_size')::int;
begin
 if operation='chat_delete' then
  target:=private.input_uuid(payload,'id');
  update private.messages set deleted_at=coalesce(deleted_at,pg_catalog.clock_timestamp())
  where id=target and author_id=viewer and kind='post' and private.visible_domain(viewer,street_id,author_id);
  if not found then perform private.fail('not_found'); end if;
  return '{"deleted":true}';
 elsif operation='chat_list' then
  if payload ? 'before' then
   item:=payload->'before';
   if pg_catalog.jsonb_typeof(item) is distinct from 'object' or not(item ?& array['created_at','id'])
    or exists(select 1 from pg_catalog.jsonb_object_keys(item) k where k not in ('created_at','id'))
    or pg_catalog.jsonb_typeof(item->'created_at') is distinct from 'string' then perform private.fail('invalid_input'); end if;
   cursor_id:=private.input_uuid(item,'id');
   begin
    cursor_time:=(item->>'created_at')::timestamptz;
    if not pg_catalog.isfinite(cursor_time) then perform private.fail('invalid_input'); end if;
   exception when invalid_datetime_format or datetime_field_overflow then perform private.fail('invalid_input'); end;
  end if;
  select coalesce(pg_catalog.jsonb_agg(private.chat_json(viewer,x) order by x.created_at desc,x.id desc),'[]') into answer
  from (select m.* from private.messages m where private.chat_visible(viewer,m)
   and (cursor_id is null or (m.created_at,m.id)<(cursor_time,cursor_id))
   order by m.created_at desc,m.id desc limit page_size+1) x;
  return pg_catalog.jsonb_build_object('messages',case when pg_catalog.jsonb_array_length(answer)>page_size then answer-page_size else answer end,
   'has_more',pg_catalog.jsonb_array_length(answer)>page_size);
 elsif operation='chat_levels' then
  if pg_catalog.jsonb_typeof(payload->'author_ids') is distinct from 'array' then perform private.fail('invalid_input'); end if;
  if pg_catalog.jsonb_array_length(payload->'author_ids')>(c->>'chat_levels_limit')::int then perform private.fail('invalid_input'); end if;
  for item in select pg_catalog.jsonb_array_elements(payload->'author_ids') loop
   target:=private.input_uuid(pg_catalog.jsonb_build_object('id',item),'id');
   if not target=any(ids) then ids:=pg_catalog.array_append(ids,target); end if;
  end loop;
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',id,'level_since',private.utc(private.chat_level(id))) order by n),'[]') into answer
  from pg_catalog.unnest(ids) with ordinality a(id,n) where private.visible_domain(viewer,null,id) and not private.blocked(viewer,id);
  return pg_catalog.jsonb_build_object('levels',answer);
 else
  if pg_catalog.jsonb_typeof(payload->'query') is distinct from 'string' then perform private.fail('invalid_input'); end if;
  purpose:=coalesce(payload->>'for','mention');
  if payload ? 'for' and (pg_catalog.jsonb_typeof(payload->'for') is distinct from 'string' or purpose not in ('mention','block')) then perform private.fail('invalid_input'); end if;
  q:=private.name_trim(payload->>'query');
  if pg_catalog.left(q,1)='@' then q:=private.name_trim(pg_catalog.substr(q,2)); end if;
  if pg_catalog.char_length(q)>(c->>'name_max')::int then perform private.fail('invalid_input'); end if;
  q:=pg_catalog.lower(pg_catalog.normalize(q,'NFKC'));
  select coalesce(pg_catalog.jsonb_agg(private.pin_person(x.id) order by x.latest desc nulls last,x.name_normalized,x.id),'[]') into answer
  from (select p.id,p.name_normalized,recent.latest from private.profiles p
   left join lateral (select max(m.created_at) latest from private.messages m where m.author_id=p.id and m.kind='post' and m.deleted_at is null and m.created_at>pg_catalog.clock_timestamp()-pg_catalog.make_interval(hours=>(c->>'message_hours')::int) and private.visible_domain(viewer,m.street_id,m.author_id)) recent on true
   where p.id<>viewer and private.visible_domain(viewer,null,p.id) and private.account_access(p.id)->>'status'='active'
   and (not private.blocked(viewer,p.id) or (purpose='block' and exists(select 1 from private.blocks b where b.blocker_id=viewer and b.blocked_id=p.id)))
   and (case when q='' then recent.latest is not null else pg_catalog.starts_with(p.name_normalized,q) end)
   order by recent.latest desc nulls last,p.name_normalized,p.id limit (c->>'member_search_limit')::int) x;
  return pg_catalog.jsonb_build_object('people',answer);
 end if;
end $$;

create or replace function private.command_handlers()
returns table(kind text, execute_function regproc, result_function regproc)
language sql immutable security definer set search_path='' as $$
 select k,case k when 'invite_create' then 'private.invite_execute'::regproc when 'sticker_create' then 'private.sticker_execute'::regproc
 when 'chat_send' then 'private.chat_send_execute'::regproc when 'pin_create' then 'private.pin_create_execute'::regproc
 when 'pin_edit' then 'private.pin_edit_execute'::regproc
 when 'pin_delete' then 'private.pin_delete_execute'::regproc
 when 'pin_attend' then 'private.pin_attend_execute'::regproc
 end,
 case when k='chat_send' then 'private.chat_result'::regproc when k like 'pin_%' then 'private.pin_result'::regproc when k='invite_create' then 'private.invite_result'::regproc when k='sticker_create' then 'private.sticker_result'::regproc end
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

-- 新しい内部関数にも既存と同じ権限を適用する。
do $$ declare f record; begin
 for f in select p.oid::regprocedure signature from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid=p.pronamespace
 where n.nspname='private' and p.proname like 'chat_%' loop
  execute pg_catalog.format('revoke all on function %s from public,anon,authenticated',f.signature);
 end loop;
end $$;
