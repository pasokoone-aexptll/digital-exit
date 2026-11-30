-- P-18: 所有者を含まない画像パス、位置の期限、共通の門、新規接続の認可。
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
   values(new_id,person_id,street,new_id::text||'.jpg',checked_at) returning * into i;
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
 if exists(select 1 from private.withdrawals where person_id=uid) and not (operation='push_registration' and payload->>'action'='remove') then perform private.fail('membership_required'); end if;
 access := private.account_access(uid);
 if op.blocked_when_inactive and access->>'status' in ('suspended','withdrawn') then perform private.fail('membership_required'); end if;
 if op.audience = 'cleanup' and not exists(select 1 from private.members m where m.id=uid and m.suspended_at is null and m.withdrawn_at is null) then perform private.fail('membership_required'); end if;
 if op.audience = 'setup' and access->>'status' not in ('setup_required','active') then perform private.fail('membership_required'); end if;
 if op.audience = 'active' and access->>'status' <> 'active' then perform private.fail('membership_required'); end if;
 if op.audience = 'operator' then perform private.operator_require(uid); end if;
 if operation = 'invite_accept' and not (access->>'consented')::boolean then perform private.fail('membership_required'); end if;
 if operation = 'consent_decline' and access->>'status' <> 'unregistered' then perform private.fail('membership_required'); end if;
 if payload is null or jsonb_typeof(payload) <> 'object' or octet_length(payload::text) > (private.constants()->>'payload_bytes')::int
 then perform private.fail('invalid_input'); end if;
 if exists(select 1 from jsonb_object_keys(payload) k where not k = any(op.keys)) then perform private.fail('invalid_input'); end if;
 case operation
 when 'withdraw_prepare','withdraw_confirm' then result:=private.withdraw_dispatch(uid,operation,payload);
 when 'push_registration' then result:=private.push_register(uid,sid,payload);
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
create or replace function private.cleanup() returns void
language plpgsql security definer set search_path='' as $$
declare t timestamptz:=pg_catalog.clock_timestamp(); c jsonb:=private.constants(); v record;
 grace interval:=pg_catalog.make_interval(hours=>(c->>'cleanup_hours')::int);
begin
 -- Auth → 滞在の順で通常操作と同じロックを取る。
 for v in select person_id,id from private.visits where state='active' and expires_at<=t order by person_id loop
  perform 1 from auth.users where id=v.person_id for update;
  if exists(select 1 from private.visits where id=v.id and state='active' and expires_at<=t) then
   perform private.visit_finish(v.id,'expired');
  end if;
 end loop;
 perform private.pin_expire();
 -- 元の行が更新されても、キャッシュにコピーした古い点の期限で消す。
 delete from private.presence_cache pc where exists(
  select 1 from pg_catalog.jsonb_array_elements(pc.groups) g
  cross join lateral pg_catalog.jsonb_array_elements(g) e
  where (e->>'received_at')::timestamptz+pg_catalog.make_interval(secs=>(c->>'presence_seconds')::int)<=t);
 delete from private.presence where expires_at<=t;
 delete from private.reports where resolved_at<=t-pg_catalog.make_interval(days=>(c->>'report_closed_days')::int)
 or created_at<=t-pg_catalog.make_interval(days=>(c->>'report_max_days')::int);
 delete from private.messages m where least(m.deleted_at,m.created_at+pg_catalog.make_interval(hours=>(c->>'message_hours')::int))<=t-grace
 and not private.report_retains('message',m.id);
 delete from private.pins p where least(p.deleted_at,p.expires_at)<=t-grace and not private.report_retains('pin',p.id);
 delete from private.notifications n where not private.notification_active(n,t);
 delete from private.push_outbox where finished_at<=t-pg_catalog.make_interval(days=>(c->>'push_history_days')::int);
 delete from private.checkin_attempts where accept_until<=t-grace;
 delete from private.commands where accept_until<=t-grace;
 delete from private.visits where ended_at<=t-grace;
 delete from private.operator_log where created_at<=t-pg_catalog.make_interval(days=>(c->>'operator_history_days')::int);
 delete from private.rate_counters where created_at<=t-pg_catalog.make_interval(days=>(c->>'counter_days')::int);
 delete from private.pin_daily_counts where day<((t-pg_catalog.make_interval(days=>(c->>'counter_days')::int)) at time zone 'Asia/Tokyo')::date;
 delete from private.mention_notices where notified_at<=t-pg_catalog.make_interval(days=>(c->>'counter_days')::int);
 delete from private.withdraw_tickets where expires_at<=t-grace;
 -- 会員化との競争は Auth ロック後に再検査。後始末中はログイン操作も拒む。
 for v in select id from auth.users where coalesce(last_sign_in_at,created_at)<=t-pg_catalog.make_interval(days=>(c->>'unregistered_days')::int) order by id for update loop
  if not exists(select 1 from private.members where id=v.id) then
   insert into private.withdrawals(person_id,stage) values(v.id,'data') on conflict do nothing;
  end if;
 end loop;
end $$;
create or replace function private.signal_authorized(topic text) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from private.members m where m.id=(select private.image_session())
 and m.suspended_at is null and m.withdrawn_at is null
 and not exists(select 1 from private.withdrawals w where w.person_id=m.id)
 and ($1='user:'||m.id::text
 or (private.account_access(m.id)->>'status'='active' and exists(
 select 1 from private.streets s where $1='street:'||s.id::text and private.visible_domain(m.id,s.id)))));
$$;
create or replace function private.review_refresh(content boolean) returns void
language plpgsql security definer set search_path='' as $$
declare s private.streets; r record; person uuid; v uuid; p uuid; center jsonb; point jsonb; ll jsonb;
 t timestamptz:=pg_catalog.clock_timestamp(); c jsonb:=private.constants(); dx numeric; grid numeric:=(c->>'presence_grid_m')::numeric;
begin
 select * into s from private.streets where review and area_xy is not null order by id limit 1 for update;
 if not found then return; end if;
 select pg_catalog.jsonb_build_object('x',avg((x->>'x')::numeric),'y',avg((x->>'y')::numeric)) into center from pg_catalog.jsonb_array_elements(s.area_xy) x;
 for r in select * from (values ('aoi','sample_aoi', (c->'review_offsets_m'->>0)::numeric),('ren','sample_ren',(c->'review_offsets_m'->>1)::numeric),('mio','sample_mio',(c->'review_offsets_m'->>2)::numeric)) q(slot,name,offset_m) loop
  select person_id into person from private.review_samples where slot=r.slot;
  if person is null then
   if not content then continue; end if;
   person:=pg_catalog.gen_random_uuid();
   insert into auth.users(id,created_at,updated_at) values(person,t,t);
   insert into private.members(id,review) values(person,true);
   insert into private.review_samples values(r.slot,person);
   insert into private.consents values(person,'18_plus',false,(select version from private.policy),t);
   insert into private.profiles(id,name,name_normalized,avatar_path,avatar_version) values(person,r.name,r.name,person||'/sample.jpg',t);

  end if;
  if content and not exists(select 1 from private.street_icons where owner_id=person and published and not hidden) then
   insert into private.street_icons(owner_id,street_id,path,published,published_at) values(person,s.id,pg_catalog.gen_random_uuid()::text||'.jpg',true,t);
  end if;
  point:=pg_catalog.jsonb_build_object('x',pg_catalog.floor(((center->>'x')::numeric+r.offset_m)/grid)*grid+grid/2,'y',pg_catalog.floor((center->>'y')::numeric/grid)*grid+grid/2);
  -- 外なら決まった点へ寄せる。PIN の座標検査と同じ多角形を使う。
  ll:=private.presence_center(pg_catalog.jsonb_build_array(point),s.area_xy);
  if not exists(select 1 from pg_catalog.jsonb_array_elements(s.area_xy)) then return; end if;
  declare g extensions.geometry; vertices extensions.geometry[]; begin
   select pg_catalog.array_agg(extensions.st_makepoint((x->>'x')::float8,(x->>'y')::float8) order by n) into vertices from pg_catalog.jsonb_array_elements(s.area_xy) with ordinality a(x,n);
   g:=extensions.st_makepolygon(extensions.st_makeline(vertices||vertices[1]));
   if not extensions.st_covers(g,extensions.st_makepoint((point->>'x')::float8,(point->>'y')::float8)) then point:=center; end if;
  end;
  select id into v from private.visits where person_id=person and state='active';
  if v is null then
   insert into private.visits(person_id,street_id,writer_session,expires_at,ghost,mode_version)
   values(person,s.id,pg_catalog.gen_random_uuid(),t+pg_catalog.make_interval(secs=>(c->>'visit_seconds')::int),false,0) returning id into v;
   update private.members set latest_visit_id=v where id=person;
  else update private.visits set expires_at=t+pg_catalog.make_interval(secs=>(c->>'visit_seconds')::int) where id=v; end if;
  insert into private.presence values(person,v,point,t,t+pg_catalog.make_interval(secs=>(c->>'presence_seconds')::int))
  on conflict(person_id) do update set visit_id=excluded.visit_id,point=excluded.point,received_at=excluded.received_at,expires_at=excluded.expires_at;
  if content then
   update private.messages set deleted_at=coalesce(deleted_at,t) where author_id=person;
   delete from private.messages m where author_id=person and not private.report_retains('message',m.id);
   insert into private.messages(street_id,author_id,kind,body) values(s.id,person,'post',case r.slot when 'aoi' then 'こんばんは' when 'ren' then '公園のほう、人いますか？' else '3人くらいいます' end);
   if r.slot<>'ren' and not exists(select 1 from private.pins where host_id=person and deleted_at is null and expires_at>=t+pg_catalog.make_interval(secs=>(c->>'review_refresh_seconds')::int)) then
    delete from private.attendances where pin_id in(select id from private.pins where host_id=person);
    update private.pins set deleted_at=coalesce(deleted_at,t) where host_id=person;
    delete from private.pins p where host_id=person and not private.report_retains('pin',p.id);
    dx:=case when r.slot='mio' then (c->>'review_pin_offset_m')::numeric else 0 end;
    ll:=private.presence_center(pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('x',(center->>'x')::numeric+dx,'y',(center->>'y')::numeric)),s.area_xy);
    insert into private.pins(host_id,street_id,body,place,recruiting,capacity,expires_at)
    values(person,s.id,case r.slot when 'aoi' then '公園でボードゲームしてます。途中参加OK' else 'この辺り、今日は静か' end,ll,r.slot='aoi',case when r.slot='aoi' then (c->>'review_pin_capacity')::int end,t+pg_catalog.make_interval(hours=>(c->>'review_pin_hours')::int)) returning id into p;
    if r.slot='aoi' then
     -- ren は後のループで作られることがあるため、参加の追加は最後に行う。
     null;
    end if;
   end if;
  end if;
 end loop;
 if content then
  insert into private.attendances(pin_id,person_id,state)
  select sample_pin.id,rs.person_id,'arrived' from private.pins sample_pin join private.review_samples a on a.person_id=sample_pin.host_id and a.slot='aoi'
  cross join private.review_samples rs where rs.slot='ren' and sample_pin.deleted_at is null and sample_pin.expires_at>t on conflict(pin_id,person_id) do nothing;
 end if;
end $$;
-- ローカルの旧形式は再投稿する。ファイルは既存の Storage 清掃で削除する。
update private.street_icons set published=false,hidden=true,
 retired_at=pg_catalog.clock_timestamp()-pg_catalog.make_interval(hours=>(private.constants()->>'cleanup_hours')::int)
where path like '%/%';
delete from private.presence_cache;

create or replace function private.cleanup_images() returns table(bucket text,path text)
language sql volatile security definer set search_path='' as $$
 select o.bucket_id,o.name from storage.objects o
 where o.bucket_id in ('avatars','street-icons')
 and not private.report_retains_image(o.bucket_id,o.name)
 and (
 exists(select 1 from private.withdrawals w where (pg_catalog.split_part(o.name,'/',1)=w.person_id::text or (o.bucket_id='street-icons' and exists(select 1 from private.street_icons i where i.path=o.name and i.owner_id=w.person_id))))
 or (o.bucket_id='avatars' and exists(select 1 from private.retired_avatars a where a.path=o.name
 and a.retired_at<=pg_catalog.clock_timestamp()-pg_catalog.make_interval(hours=>(private.constants()->>'cleanup_hours')::int)))
 or (o.bucket_id='street-icons' and exists(select 1 from private.street_icons i where i.path=o.name
 and i.retired_at<=pg_catalog.clock_timestamp()-pg_catalog.make_interval(hours=>(private.constants()->>'cleanup_hours')::int)))
 or (coalesce(o.updated_at,o.created_at)<=pg_catalog.clock_timestamp()-pg_catalog.make_interval(hours=>(private.constants()->>'cleanup_hours')::int)
 and not exists(select 1 from private.profiles p where o.bucket_id='avatars' and p.avatar_path=o.name)
 and not exists(select 1 from private.retired_avatars a where o.bucket_id='avatars' and a.path=o.name)
 and not exists(select 1 from private.street_icons i where o.bucket_id='street-icons' and i.path=o.name and (i.published_at is not null or i.retired_at is not null)))
 );
$$;
