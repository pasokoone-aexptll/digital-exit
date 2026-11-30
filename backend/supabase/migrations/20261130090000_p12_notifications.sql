-- P-12: お知らせの一覧・了解と Push の送信待ち記録。配信・清掃は P-16。
create or replace function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000,"command_lifetime_seconds":600,"command_rate_window_seconds":60,"command_rate_limit":120,"name_min":1,"name_max":10,"image_min_bytes":1,"image_max_bytes":2097152,"icon_upload_seconds":86400,"invite_days":7,"invite_weekly_limit":10,"invite_policy_max":1000,"operator_reason_min":1,"operator_reason_max":500,"sticker_name_min":1,"sticker_name_max":30,"sticker_id_length":16,"area_min_stickers":3,"area_min_square_meters":1,"attempt_seconds":120,"attempt_rate_seconds":60,"attempt_rate_limit":10,"visit_seconds":10800,"level_seconds":1800,"arrival_suppression_seconds":600,"observation_past_seconds":120,"observation_future_seconds":5,"presence_radius_m":20,"presence_cache_seconds":5,"presence_seconds":600,"presence_grid_m":10,"presence_grid_tolerance_m":0.001,"pin_body_min":1,"pin_body_max":500,"pin_durations_min":[15,30,60,180,360,720,1440],"pin_daily_limit":4,"pin_active_limit":2,"pin_recruit_limit":1,"pin_capacity_min":1,"pin_capacity_max":100,"notification_days":7,"message_hours":72}'::jsonb;
$$;
create or replace function private.operations() returns table(name text, audience text, blocked_when_inactive boolean, keys text[])
language sql immutable security definer set search_path = '' as $$
 values ('notification_list','active',true,array[]::text[]),('notification_ack','active',true,array['id']),('pin_list','active',true,array[]::text[]),('pin_get','active',true,array['id']),('time','login',false,array[]::text[]),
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


-- 元の PIN・投稿の清掃でお知らせ自体を失わない。
alter table private.notifications drop constraint notifications_pin_id_fkey,
 add constraint notifications_pin_id_fkey foreign key(pin_id) references private.pins(id) on delete set null;
alter table private.notifications drop constraint notifications_message_id_fkey,
 add constraint notifications_message_id_fkey foreign key(message_id) references private.messages(id) on delete set null;
alter table private.notifications add constraint notifications_kind_check
 check(kind in ('pin_joined','pin_changed','pin_deleted','pin_ended','pin_removed','mention','report_handled'));

create table private.push_outbox (
 id uuid primary key default pg_catalog.gen_random_uuid(),
 notification_id uuid unique references private.notifications(id) on delete set null,
 state text not null default 'pending' check(state in ('pending','sent','cancelled')),
 next_attempt_at timestamptz not null default pg_catalog.clock_timestamp(),
 attempts integer not null default 0 check(attempts>=0),
 finished_at timestamptz,
 check((state='pending') = (finished_at is null))
);
create index push_outbox_due on private.push_outbox(next_attempt_at,id) where state='pending';
alter table private.push_outbox enable row level security;
revoke all on private.push_outbox from public,anon,authenticated;

create function private.notification_active(n private.notifications, at_time timestamptz) returns boolean
language sql immutable security definer set search_path='' as $$
 select n.id is not null and n.acknowledged_at is null
 and n.created_at > at_time-pg_catalog.make_interval(days=>(private.constants()->>'notification_days')::int);
$$;

-- P-16 の送信側もこの候補から選び、送信直前に再検査する。
-- 時刻で除外するため、清掃や一覧の取得がなくても期限切れを送らない。
create function private.push_pending() returns setof private.push_outbox
language sql volatile security definer set search_path='' as $$
 select o.* from private.push_outbox o join private.notifications n on n.id=o.notification_id
 where o.state='pending' and o.next_attempt_at<=pg_catalog.clock_timestamp()
 and private.notification_active(n,pg_catalog.clock_timestamp()) order by o.next_attempt_at,o.id;
$$;

create function private.notification_cancel_push() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if tg_op='DELETE' or new.acknowledged_at is not null then
  update private.push_outbox set state='cancelled',finished_at=pg_catalog.clock_timestamp()
  where notification_id=old.id and state='pending';
 end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end $$;
create trigger notification_cancel_push before delete or update of acknowledged_at on private.notifications
 for each row execute function private.notification_cancel_push();

create or replace function private.notification_create(recipient uuid, kind text, pin uuid default null, person uuid default null, message uuid default null) returns uuid
language plpgsql security definer set search_path='' as $$
declare result uuid; host uuid;
begin
 if kind is null or kind not in ('pin_joined','pin_changed','pin_deleted','pin_ended','pin_removed','mention','report_handled') then
  perform private.fail('invalid_input');
 end if;
 -- PIN の操作と同じ順番でロックし、未了解の置換を直列化する。
 if pin is not null then select host_id into host from private.pins where id=pin for update; end if;
 if private.blocked(recipient,person) or private.blocked(recipient,host) then return null; end if;
 if kind='pin_changed' then
  delete from private.notifications n where n.recipient_id=recipient and n.pin_id=pin and n.kind='pin_changed' and n.acknowledged_at is null;
 end if;
 insert into private.notifications(recipient_id,kind,pin_id,person_id,message_id)
 values(recipient,kind,pin,person,message) returning id into result;
 -- この7種類はすべて §7-2 の「送る」。本文・名前・文の写しは持たない。
 insert into private.push_outbox(notification_id) values(result);
 return result;
end $$;

-- P-14 がブロック成立時に呼ぶ。解除しても過去のお知らせを戻さない。
create function private.notification_remove_between(a uuid,b uuid) returns void
language sql security definer set search_path='' as $$
 delete from private.notifications n where
 (n.recipient_id=a and (n.person_id=b or exists(select 1 from private.pins p where p.id=n.pin_id and p.host_id=b)))
 or (n.recipient_id=b and (n.person_id=a or exists(select 1 from private.pins p where p.id=n.pin_id and p.host_id=a)));
$$;

create function private.notification_dispatch(viewer uuid,operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare target uuid; answer jsonb;
begin
 if operation='notification_ack' then
  target:=private.input_uuid(payload,'id');
  -- 存在・所有者を漏らさず、本人の行だけ了解にする。
  update private.notifications set acknowledged_at=pg_catalog.clock_timestamp()
  where id=target and recipient_id=viewer and acknowledged_at is null;
  return '{"acked":true}'::jsonb;
 end if;
 select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'id',n.id,'kind',n.kind,'created_at',private.utc(n.created_at),'pin_id',n.pin_id,
  'pin_body',case when private.pin_visible(viewer,p) then p.body end,
  'actor',case when n.person_id is not null then private.pin_person(n.person_id) end,
  'message_id',case when m.deleted_at is null
   and m.created_at>pg_catalog.clock_timestamp()-pg_catalog.make_interval(hours=>(private.constants()->>'message_hours')::int)
   and private.visible_domain(viewer,m.street_id,m.author_id) and not private.blocked(viewer,m.author_id) then m.id end
 ) order by n.created_at desc,n.id),'[]'::jsonb) into answer
 from private.notifications n left join private.pins p on p.id=n.pin_id left join private.messages m on m.id=n.message_id
 where n.recipient_id=viewer and private.notification_active(n,pg_catalog.clock_timestamp());
 return pg_catalog.jsonb_build_object('items',answer);
end $$;
revoke all on function private.notification_active(private.notifications,timestamptz) from public,anon,authenticated;
revoke all on function private.push_pending() from public,anon,authenticated;
revoke all on function private.notification_cancel_push() from public,anon,authenticated;
revoke all on function private.notification_remove_between(uuid,uuid) from public,anon,authenticated;
revoke all on function private.notification_dispatch(uuid,text,jsonb) from public,anon,authenticated;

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
