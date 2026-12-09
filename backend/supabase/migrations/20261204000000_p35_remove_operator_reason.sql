-- P-35: 運営の理由を廃止。旧クライアントの reason は検査・保存しない。
begin;

create or replace function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000,"command_lifetime_seconds":600,"command_rate_window_seconds":60,"command_rate_limit":120,"name_min":1,"name_max":10,"image_min_bytes":1,"image_max_bytes":2097152,"icon_upload_seconds":86400,"invite_days":7,"invite_weekly_limit":10,"invite_policy_max":1000,"sticker_name_min":1,"sticker_name_max":30,"sticker_id_length":16,"area_min_stickers":3,"area_min_square_meters":1,"attempt_seconds":120,"attempt_rate_seconds":60,"attempt_rate_limit":10,"visit_seconds":10800,"level_seconds":1800,"arrival_suppression_seconds":600,"observation_past_seconds":120,"observation_future_seconds":5,"presence_radius_m":20,"presence_cache_seconds":5,"presence_seconds":600,"presence_grid_m":10,"presence_grid_tolerance_m":0.001,"pin_body_min":1,"pin_body_max":500,"pin_durations_min":[15,30,60,180,360,720,1440],"pin_daily_limit":4,"pin_active_limit":2,"pin_recruit_limit":1,"pin_capacity_min":1,"pin_capacity_max":100,"notification_days":7,"message_hours":72,"chat_body_min":1,"chat_body_max":500,"chat_short_seconds":10,"chat_short_limit":5,"chat_long_seconds":60,"chat_long_limit":20,"mention_limit":5,"mention_interval_seconds":300,"chat_page_size":50,"chat_levels_limit":100,"member_search_limit":20,"report_description_max":1000,"report_rate_seconds":60,"report_rate_limit":10,"operator_page_size":100,"policy_version_min":1,"policy_version_max":100,"cleanup_hours":24,"unregistered_days":30,"push_history_days":7,"report_closed_days":30,"report_max_days":180,"operator_history_days":90,"counter_days":7,"withdraw_ticket_seconds":600,"withdraw_retry_seconds":300,"push_retry_seconds":[60,300,1800],"apns_refresh_seconds":2400,"worker_timeout_ms":10000,"key_years":1,"key_overlap_days":7,"review_offsets_m":[5,-5,80],"review_pin_offset_m":-30,"review_refresh_seconds":3600,"review_pin_capacity":6,"review_pin_hours":24,"signal_seconds":2}'::jsonb;
$$;

create function private.operator_record(person_id uuid, operation text, target_id uuid) returns void
language sql security definer set search_path='' as $$
 insert into private.operator_log(operator_id,operation,target_id) values(person_id,operation,target_id);
$$;
revoke all on function private.operator_record(uuid,text,uuid) from public, anon, authenticated;

create or replace function private.sticker_execute(person_id uuid, body jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare street uuid; name text; place jsonb; result uuid;
begin
 perform private.operator_require(person_id);
 if pg_catalog.jsonb_typeof(body) is distinct from 'object' then perform private.fail('invalid_input'); end if;
 if exists(select 1 from pg_catalog.jsonb_object_keys(body) k where k not in ('name','place','reason'))
  or pg_catalog.jsonb_typeof(body->'name') is distinct from 'string' then perform private.fail('invalid_input'); end if;
 name:=private.name_trim(body->>'name');
 if pg_catalog.char_length(name) not between (private.constants()->>'sticker_name_min')::int and (private.constants()->>'sticker_name_max')::int
  or name !~ '^[A-Za-z0-9 -]+$' then perform private.fail('invalid_input'); end if;
 if private.content_blocked(name) then perform private.fail('content_blocked'); end if;
 place:=private.sticker_place(body->'place');
 select id into strict street from private.streets where not review for update;
 result:=private.sticker_new(street,name,place);
 perform private.operator_record(person_id,'sticker_create',result);
 return result;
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
  select coalesce(pg_catalog.jsonb_agg(private.sticker_row(x) order by x.created_at,x.id),'[]'::jsonb) into result from private.stickers x where street_id=street.id;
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

create or replace function private.operator_dispatch(actor uuid,operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare c jsonb:=private.constants(); page_size int:=(c->>'operator_page_size')::int;
 answer jsonb; item jsonb; cursor_id uuid; cursor_time timestamptz; q text:=''; target uuid;
 t timestamptz; wanted boolean; lim bigint; r private.reports; i private.invitations;
 p private.pins; visit_id uuid; changed boolean; filter_value text; new_version text;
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
   from (select m.* from private.members m left join private.profiles pr on pr.id=m.id where not m.review and m.withdrawn_at is null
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
   filter_value:=item#>>'{}';
   if pg_catalog.char_length(filter_value) not between (c->>'filter_word_min')::int and (c->>'filter_word_max')::int or private.filter_normalize(filter_value)='' then perform private.fail('invalid_input'); end if;
  end loop;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('private.filter_words',0));
  delete from private.filter_words where word in (select pg_catalog.jsonb_array_elements_text(payload->'remove'));
  if (select count(*) from (select word from private.filter_words union select pg_catalog.jsonb_array_elements_text(payload->'add')) w)>(c->>'filter_words_max')::int then perform private.fail('invalid_input'); end if;
  insert into private.filter_words(word) select distinct pg_catalog.jsonb_array_elements_text(payload->'add') on conflict do nothing;
  answer:=pg_catalog.jsonb_build_object('words',(select coalesce(pg_catalog.jsonb_agg(word order by word),'[]') from private.filter_words));
  target:=actor;
 elsif operation='op_policy_raise' then
  if pg_catalog.jsonb_typeof(payload->'version') is distinct from 'string' then perform private.fail('invalid_input'); end if;
  new_version:=payload->>'version';
  if pg_catalog.char_length(new_version) not between (c->>'policy_version_min')::int and (c->>'policy_version_max')::int then perform private.fail('invalid_input'); end if;
  perform 1 from private.policy for update;
  insert into private.policy_versions values(new_version) on conflict do nothing;
  if not found then perform private.fail('invalid_input'); end if;
  update private.policy set version=new_version;
  target:=actor; answer:=pg_catalog.jsonb_build_object('version',new_version);
 else perform private.fail('invalid_input');
 end if;
 perform private.operator_record(actor,operation,target);
 return answer;
end $$;

drop function private.operator_reason(jsonb);
drop function private.operator_record(uuid,text,uuid,text);
alter table private.operator_log drop column reason;
commit;
