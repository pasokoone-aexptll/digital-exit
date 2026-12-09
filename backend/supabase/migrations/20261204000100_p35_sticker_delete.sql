-- P-35: ステッカーの論理削除。参照・ID・公開時の場所は残す。
begin;
alter table private.stickers drop constraint stickers_state_check;
alter table private.stickers add constraint stickers_state_check
 check(state in ('registered','verified_locked','installed','published','suspended','replaced','deleted'));

create or replace function private.operations() returns table(name text, audience text, blocked_when_inactive boolean, keys text[])
language sql immutable security definer set search_path = '' as $$
 values ('withdraw_prepare','login',false,array[]::text[]),('withdraw_confirm','login',false,array['ticket']),('push_registration','login',false,array['action','environment','token']),('op_members','operator',true,array['query','after']),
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
 ('op_sticker_delete','operator',true,array['id','reason']),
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

create or replace function private.street_area(street uuid, ids jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare selected uuid[]; hull extensions.geometry; ll extensions.geometry; xy jsonb; lat_lon jsonb;
begin
 if pg_catalog.jsonb_typeof(ids) is distinct from 'array' then perform private.fail('invalid_input'); end if;
 if exists(select 1 from pg_catalog.jsonb_array_elements(ids) v where pg_catalog.jsonb_typeof(v)<>'string' or v#>>'{}' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') then perform private.fail('invalid_input'); end if;
 select pg_catalog.array_agg(distinct (v#>>'{}')::uuid) into selected from pg_catalog.jsonb_array_elements(ids) v;
 if exists(select 1 from private.stickers where street_id=street and id=any(selected) and state='deleted') then perform private.fail('not_found'); end if;
 if coalesce(pg_catalog.cardinality(selected),0)<(private.constants()->>'area_min_stickers')::int then perform private.fail('invalid_input'); end if;
 if (select count(*) from private.stickers where id=any(selected) and street_id=street and state in ('installed','published'))<>pg_catalog.cardinality(selected) then perform private.fail('invalid_input'); end if;
 begin
  select extensions.st_forcepolygonccw(extensions.st_convexhull(extensions.st_collect(
   extensions.st_transform(extensions.st_setsrid(extensions.st_makepoint((place->>'lon')::float8,(place->>'lat')::float8),4326),private.geographic_projection(),private.street_projection()))))
   into hull from private.stickers where id=any(selected) and street_id=street;
 exception when internal_error then perform private.fail('invalid_input'); end;
 if extensions.st_area(hull)<(private.constants()->>'area_min_square_meters')::float8 then perform private.fail('invalid_input'); end if;
 ll:=extensions.st_transform(hull,private.street_projection(),private.geographic_projection());
 select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('x',extensions.st_x(extensions.st_pointn(extensions.st_exteriorring(hull),n)),
 'y',extensions.st_y(extensions.st_pointn(extensions.st_exteriorring(hull),n))) order by n),
 pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('lat',extensions.st_y(extensions.st_pointn(extensions.st_exteriorring(ll),n)),
 'lon',extensions.st_x(extensions.st_pointn(extensions.st_exteriorring(ll),n))) order by n)
 into xy,lat_lon from pg_catalog.generate_series(1,extensions.st_npoints(hull)-1) n;
 return pg_catalog.jsonb_build_object('area',lat_lon,'xy',xy);
end $$;

create or replace function private.street_dispatch(person_id uuid, operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare street private.streets; s private.stickers; area jsonb; result jsonb; new_id uuid;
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
  select coalesce(pg_catalog.jsonb_agg(private.sticker_row(x) order by x.created_at,x.id),'[]'::jsonb) into result from private.stickers x where street_id=street.id and x.state<>'deleted';
  return pg_catalog.jsonb_build_object('stickers',result,'area_version',street.area_version);
 end if;
 if operation in ('op_area_preview','op_area_publish') then
  area:=private.street_area(street.id,payload->'ids');
  if operation='op_area_preview' then return area-'xy'; end if;
  update private.streets set area_version=coalesce(area_version,0)+1,area_lat_lon=area->'area',area_xy=area->'xy' where id=street.id returning * into street;
  update private.stickers set published_place=null,state=case when state='published' then 'installed' else state end,
   updated_at=case when state='published' then pg_catalog.clock_timestamp() else updated_at end where street_id=street.id and published_place is not null;
  update private.stickers set state='published',published_place=place,updated_at=pg_catalog.clock_timestamp()
   where street_id=street.id and id in (select (v#>>'{}')::uuid from pg_catalog.jsonb_array_elements(payload->'ids') v);
  perform private.operator_record(person_id,operation,street.id);
  return pg_catalog.jsonb_build_object('area_version',street.area_version,'area',street.area_lat_lon);
 end if;
 if pg_catalog.jsonb_typeof(payload->'id') is distinct from 'string' or payload->>'id' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then perform private.fail('invalid_input'); end if;
 select * into s from private.stickers where id=(payload->>'id')::uuid and street_id=street.id for update;
 if not found then perform private.fail('not_found'); end if;
 if operation='op_sticker_delete' then
  if s.state<>'deleted' then
   update private.stickers set state='deleted',updated_at=pg_catalog.clock_timestamp() where id=s.id;
   perform private.operator_record(person_id,operation,s.id);
  end if;
  return '{"deleted":true}'::jsonb;
 end if;
 if s.state='deleted' then perform private.fail('not_found'); end if;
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
 perform private.operator_record(person_id,operation,s.id);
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
 when 'street_get','op_stickers','op_sticker_step','op_sticker_move','op_sticker_replace','op_sticker_suspend','op_sticker_delete','op_area_preview','op_area_publish' then result := private.street_dispatch(uid,operation,payload);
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

commit;
