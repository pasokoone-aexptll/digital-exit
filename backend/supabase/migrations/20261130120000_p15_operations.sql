-- P-15: 会員・通報・招待・禁止語・規約の運営操作。
create or replace function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000,"command_lifetime_seconds":600,"command_rate_window_seconds":60,"command_rate_limit":120,"name_min":1,"name_max":10,"image_min_bytes":1,"image_max_bytes":2097152,"icon_upload_seconds":86400,"invite_days":7,"invite_weekly_limit":10,"invite_policy_max":1000,"operator_reason_min":1,"operator_reason_max":500,"sticker_name_min":1,"sticker_name_max":30,"sticker_id_length":16,"area_min_stickers":3,"area_min_square_meters":1,"attempt_seconds":120,"attempt_rate_seconds":60,"attempt_rate_limit":10,"visit_seconds":10800,"level_seconds":1800,"arrival_suppression_seconds":600,"observation_past_seconds":120,"observation_future_seconds":5,"presence_radius_m":20,"presence_cache_seconds":5,"presence_seconds":600,"presence_grid_m":10,"presence_grid_tolerance_m":0.001,"pin_body_min":1,"pin_body_max":500,"pin_durations_min":[15,30,60,180,360,720,1440],"pin_daily_limit":4,"pin_active_limit":2,"pin_recruit_limit":1,"pin_capacity_min":1,"pin_capacity_max":100,"notification_days":7,"message_hours":72,"chat_body_min":1,"chat_body_max":500,"chat_short_seconds":10,"chat_short_limit":5,"chat_long_seconds":60,"chat_long_limit":20,"mention_limit":5,"mention_interval_seconds":300,"chat_page_size":50,"chat_levels_limit":100,"member_search_limit":20,"report_description_max":1000,"report_rate_seconds":60,"report_rate_limit":10,"operator_page_size":100,"policy_version_min":1,"policy_version_max":100}'::jsonb;
$$;
create or replace function private.operations() returns table(name text, audience text, blocked_when_inactive boolean, keys text[])
language sql immutable security definer set search_path = '' as $$
 values ('op_members','operator',true,array['query','after']),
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


-- 使用済みの版は同意・会員の寿命に依存せず残す。
create table private.policy_versions(version text primary key);
insert into private.policy_versions select version from private.policy union select policy_version from private.consents;
alter table private.policy_versions enable row level security;
revoke all on private.policy_versions from public,anon,authenticated;
create index on private.members(created_at,id) where not review;
create index on private.invitations(created_at,id);
create index on private.reports(state,created_at,id);

-- P-16 で push_devices の削除をここに実装する。
create function private.member_push_clear(person uuid) returns void
language plpgsql security definer set search_path='' as $$ begin return; end $$;

create function private.operator_report_visible(r private.reports) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from private.members m where m.id=r.reporter_id and not m.review)
 and exists(select 1 from private.members m where m.id=r.target_owner_id and not m.review and m.withdrawn_at is null)
 and not exists(select 1 from private.messages m join private.streets s on s.id=m.street_id where m.id=r.message_id and s.review)
 and not exists(select 1 from private.pins p join private.streets s on s.id=p.street_id where p.id=r.pin_id and s.review)
 and not exists(select 1 from private.street_icons i join private.streets s on s.id=i.street_id where i.id=r.icon_id and s.review);
$$;
create function private.operator_report_json(r private.reports, detail boolean default false) returns jsonb
language sql stable security definer set search_path='' as $$
 select pg_catalog.jsonb_build_object('id',r.id,'target_kind',r.target_kind,'target_id',r.target_id,
 'reason',r.reason,'description',r.description,'reporter',private.pin_person(r.reporter_id),
 'target_person',private.pin_person(r.target_owner_id),'created_at',private.utc(r.created_at),
 'state',case r.state when 'pending' then 'open' else 'closed' end)
 || case when detail then pg_catalog.jsonb_build_object('evidence',case when r.target_kind='message'
 then pg_catalog.jsonb_build_object('body',(select body from private.messages where id=r.message_id)) else r.evidence end) else '{}'::jsonb end;
$$;
create function private.operator_time(value jsonb) returns timestamptz
language plpgsql immutable security definer set search_path='' as $$
declare t timestamptz;
begin
 if pg_catalog.jsonb_typeof(value) is distinct from 'string' then perform private.fail('invalid_input'); end if;
 t:=(value#>>'{}')::timestamptz;
 if not pg_catalog.isfinite(t) then perform private.fail('invalid_input'); end if;
 return t;
exception when invalid_datetime_format or datetime_field_overflow then perform private.fail('invalid_input');
end $$;

create function private.operator_dispatch(actor uuid,operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare c jsonb:=private.constants(); page_size int:=(c->>'operator_page_size')::int;
 answer jsonb; item jsonb; cursor_id uuid; cursor_time timestamptz; q text:=''; target uuid;
 why text; t timestamptz; wanted boolean; lim bigint; r private.reports; i private.invitations;
 p private.pins; visit_id uuid; changed boolean; word text; version text;
begin
 if operation in ('op_members','op_invites','op_reports') then
  item:=case when operation='op_invites' then payload->'before' else payload->'after' end;
  if item is not null then
   if pg_catalog.jsonb_typeof(item) is distinct from 'object' or not(item ?& array['created_at','id']) then perform private.fail('invalid_input'); end if;
   if exists(select 1 from pg_catalog.jsonb_object_keys(item) k where k not in ('created_at','id')) then perform private.fail('invalid_input'); end if;
   cursor_id:=private.input_uuid(item,'id'); cursor_time:=private.operator_time(item->'created_at');
   -- 返したミリ秒から内部精度を復元し、同じミリ秒の行を飛ばさない。
   if operation='op_members' then
    select coalesce((select m.created_at from private.members m where m.id=cursor_id and not m.review and private.utc(m.created_at)=private.utc(cursor_time)),cursor_time) into cursor_time;
   elsif operation='op_invites' then
    select coalesce((select x.created_at from private.invitations x join private.members m on m.id=x.issuer_id and not m.review where x.id=cursor_id and private.utc(x.created_at)=private.utc(cursor_time)),cursor_time) into cursor_time;
   else
    select coalesce((select x.created_at from private.reports x where x.id=cursor_id and private.operator_report_visible(x) and private.utc(x.created_at)=private.utc(cursor_time)),cursor_time) into cursor_time;
   end if;
  end if;
  if operation='op_members' then
   if payload ? 'query' then
    if pg_catalog.jsonb_typeof(payload->'query') is distinct from 'string' then perform private.fail('invalid_input'); end if;
    q:=pg_catalog.lower(pg_catalog.normalize(private.name_trim(payload->>'query'),'NFKC'));
   end if;
   select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('person',private.pin_person(x.id),
    'status',private.account_access(x.id)->'status','restricted_until',private.account_access(x.id)->'restricted_until',
    'weekly_limit',coalesce(ip.weekly_limit,(c->>'invite_weekly_limit')::int),'invite_paused',coalesce(ip.paused,false),
    'created_at',private.utc(x.created_at)) order by x.created_at,x.id),'[]') into answer
   from (select m.* from private.members m left join private.profiles pr on pr.id=m.id where not m.review
    and (q='' or pg_catalog.starts_with(pr.name_normalized,q)) and (cursor_id is null or (m.created_at,m.id)>(cursor_time,cursor_id))
    order by m.created_at,m.id limit page_size) x left join private.invite_policies ip on ip.person_id=x.id;
   return pg_catalog.jsonb_build_object('members',answer);
  elsif operation='op_invites' then
   select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',x.id,'issuer',private.pin_person(x.issuer_id),
    'recipient',private.pin_person(x.recipient_id),'state',private.invite_state(x,pg_catalog.clock_timestamp()),
    'created_at',private.utc(x.created_at),'expires_at',private.utc(x.expires_at)) order by x.created_at desc,x.id desc),'[]') into answer
   from (select inv.* from private.invitations inv join private.members m on m.id=inv.issuer_id and not m.review
    where not exists(select 1 from private.members rm where rm.id=inv.recipient_id and rm.review)
    and (cursor_id is null or (inv.created_at,inv.id)<(cursor_time,cursor_id)) order by inv.created_at desc,inv.id desc limit page_size) x;
   return pg_catalog.jsonb_build_object('invites',answer);
  else
   if pg_catalog.jsonb_typeof(payload->'state') is distinct from 'string' or payload->>'state' not in ('open','closed') then perform private.fail('invalid_input'); end if;
   select coalesce(pg_catalog.jsonb_agg(private.operator_report_json(x) order by x.created_at,x.id),'[]') into answer
   from (select rr.* from private.reports rr where private.operator_report_visible(rr)
    and (rr.state='pending')=(payload->>'state'='open') and (cursor_id is null or (rr.created_at,rr.id)>(cursor_time,cursor_id))
    order by rr.created_at,rr.id limit page_size+1) x;
   return pg_catalog.jsonb_build_object('reports',case when pg_catalog.jsonb_array_length(answer)>page_size then answer-page_size else answer end,
    'has_more',pg_catalog.jsonb_array_length(answer)>page_size);
  end if;
 end if;
 if operation='op_filter_words' then
  return pg_catalog.jsonb_build_object('words',(select coalesce(pg_catalog.jsonb_agg(word order by word),'[]') from private.filter_words));
 end if;
 if operation='op_report_get' then
  target:=private.input_uuid(payload,'id');
  select * into r from private.reports rr where rr.id=target and private.operator_report_visible(rr);
  if not found then perform private.fail('not_found'); end if;
  return private.operator_report_json(r,true);
 end if;
 why:=private.operator_reason(payload);
 if operation in ('op_member_suspend','op_member_restrict','op_invite_policy') then
  target:=private.input_uuid(payload,'id');
  perform 1 from private.members where id=target and not review and withdrawn_at is null for update;
  if not found then perform private.fail('not_found'); end if;
  if operation='op_member_suspend' then
   if pg_catalog.jsonb_typeof(payload->'suspended') is distinct from 'boolean' then perform private.fail('invalid_input'); end if;
   wanted:=(payload->>'suspended')::boolean;
   if target=actor and wanted then perform private.fail('invalid_input'); end if;
   update private.members set suspended_at=case when wanted then coalesce(suspended_at,pg_catalog.clock_timestamp()) end where id=target;
   if wanted then
    for visit_id in select id from private.visits where person_id=target and state='active' order by id for update loop
     perform private.visit_finish(visit_id,'suspended');
    end loop;
    for p in select * from private.pins where host_id=target order by id for update loop
     if p.deleted_at is null then
      update private.pins set deleted_at=pg_catalog.clock_timestamp(),deleted_reason='suspended',version=p.version+1 where id=p.id;
      perform private.pin_clear(p.id,'pin_deleted');
     end if;
    end loop;
    delete from private.attendances where person_id=target;
    delete from private.notifications where recipient_id=target;
    perform private.member_push_clear(target);
   end if;
  elsif operation='op_member_restrict' then
   if not(payload ? 'until') then perform private.fail('invalid_input'); end if;
   if payload->'until'='null'::jsonb then delete from private.restrictions where id=target;
   else
    t:=pg_catalog.date_trunc('minute',private.operator_time(payload->'until'));
    if t<=pg_catalog.clock_timestamp() then perform private.fail('invalid_input'); end if;
    insert into private.restrictions values(target,t) on conflict(id) do update set until_at=excluded.until_at;
   end if;
  else
   lim:=private.input_integer(payload,'weekly_limit');
   if lim>(c->>'invite_policy_max')::int or pg_catalog.jsonb_typeof(payload->'paused') is distinct from 'boolean' then perform private.fail('invalid_input'); end if;
   insert into private.invite_policies values(target,lim,(payload->>'paused')::boolean)
    on conflict(person_id) do update set weekly_limit=excluded.weekly_limit,paused=excluded.paused;
  end if;
  answer:='{"updated":true}';
 elsif operation='op_invite_disable' then
  target:=private.input_uuid(payload,'id');
  select inv.* into i from private.invitations inv join private.members m on m.id=inv.issuer_id and not m.review
   where inv.id=target and not exists(select 1 from private.members rm where rm.id=inv.recipient_id and rm.review) for update of inv;
  if not found then perform private.fail('not_found'); end if;
  if i.used_at is not null then perform private.fail('invalid_input'); end if;
  update private.invitations set revoked_at=coalesce(revoked_at,pg_catalog.clock_timestamp()) where id=target;
  answer:='{"revoked":true}';
 elsif operation in ('op_report_resolve','op_message_delete','op_pin_delete','op_image_hide') then
  target:=private.input_uuid(payload,case when operation='op_report_resolve' then 'id' else 'report_id' end);
  select * into r from private.reports rr where rr.id=target and private.operator_report_visible(rr) for update;
  if not found then perform private.fail('not_found'); end if;
  if operation='op_report_resolve' then
   if pg_catalog.jsonb_typeof(payload->'resolution') is distinct from 'string' or payload->>'resolution' not in ('handled','no_action') then perform private.fail('invalid_input'); end if;
   if r.state<>'pending' then return '{"resolved":true}'; end if;
   update private.reports set state=case when payload->>'resolution'='handled' then 'handled' else 'unnecessary' end,resolved_at=pg_catalog.clock_timestamp() where id=target;
   if payload->>'resolution'='handled' then perform private.notification_create(r.reporter_id,'report_handled'); end if;
   answer:='{"resolved":true}';
  elsif operation='op_message_delete' then
   if r.target_kind<>'message' then perform private.fail('invalid_input'); end if;
   update private.messages set deleted_at=pg_catalog.clock_timestamp() where id=r.message_id and deleted_at is null;
   if not found then return '{"deleted":true}'; end if;
   answer:='{"deleted":true}';
  elsif operation='op_pin_delete' then
   if r.target_kind<>'pin' then perform private.fail('invalid_input'); end if;
   update private.pins set deleted_at=pg_catalog.clock_timestamp(),deleted_reason='operator',version=version+1 where id=r.pin_id and deleted_at is null;
   if not found then return '{"deleted":true}'; end if;
   perform private.pin_clear(r.pin_id,'pin_deleted'); answer:='{"deleted":true}';
  else
   if r.target_kind not in ('avatar','street_icon') then perform private.fail('invalid_input'); end if;
   if r.target_kind='avatar' then
    -- 差し替えと同じプロフィールのロック。旧版だけの停止は新しい写真に影響しない。
    perform 1 from private.profiles where id=r.target_owner_id for update;
    update private.profiles set avatar_hidden=true where id=r.target_owner_id and avatar_path=r.image_path
     and private.utc(avatar_version)=r.target_version and not avatar_hidden;
    changed:=found;
    update private.retired_avatars set hidden=true where owner_id=r.target_owner_id and path=r.image_path and private.utc(version)=r.target_version and not hidden;
    changed:=changed or found;
   else
    update private.street_icons set hidden=true where id=r.icon_id and not hidden;
    changed:=found;
   end if;
   if not changed then return '{"hidden":true}'; end if;
   answer:='{"hidden":true}';
  end if;
 elsif operation='op_filter_words_set' then
  if pg_catalog.jsonb_typeof(payload->'add') is distinct from 'array' or pg_catalog.jsonb_typeof(payload->'remove') is distinct from 'array' then perform private.fail('invalid_input'); end if;
  for item in select pg_catalog.jsonb_array_elements((payload->'add')||(payload->'remove')) loop
   if pg_catalog.jsonb_typeof(item) is distinct from 'string' then perform private.fail('invalid_input'); end if;
   word:=item#>>'{}';
   if pg_catalog.char_length(word) not between (c->>'filter_word_min')::int and (c->>'filter_word_max')::int or private.filter_normalize(word)='' then perform private.fail('invalid_input'); end if;
  end loop;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('private.filter_words',0));
  delete from private.filter_words where word in (select pg_catalog.jsonb_array_elements_text(payload->'remove'));
  if (select count(*) from (select word from private.filter_words union select pg_catalog.jsonb_array_elements_text(payload->'add')) w)>(c->>'filter_words_max')::int then perform private.fail('invalid_input'); end if;
  insert into private.filter_words(word) select distinct pg_catalog.jsonb_array_elements_text(payload->'add') on conflict do nothing;
  answer:=pg_catalog.jsonb_build_object('words',(select coalesce(pg_catalog.jsonb_agg(word order by word),'[]') from private.filter_words));
  target:=actor;
 elsif operation='op_policy_raise' then
  if pg_catalog.jsonb_typeof(payload->'version') is distinct from 'string' then perform private.fail('invalid_input'); end if;
  version:=payload->>'version';
  if pg_catalog.char_length(version) not between (c->>'policy_version_min')::int and (c->>'policy_version_max')::int then perform private.fail('invalid_input'); end if;
  perform 1 from private.policy for update;
  insert into private.policy_versions values(version) on conflict do nothing;
  if not found then perform private.fail('invalid_input'); end if;
  update private.policy set version=operator_dispatch.version;
  target:=actor; answer:=pg_catalog.jsonb_build_object('version',version);
 else perform private.fail('invalid_input');
 end if;
 perform private.operator_record(actor,operation,target,why);
 return answer;
end $$;
revoke all on function private.member_push_clear(uuid),private.operator_report_visible(private.reports),
 private.operator_report_json(private.reports,boolean),private.operator_time(jsonb),private.operator_dispatch(uuid,text,jsonb) from public,anon,authenticated;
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

