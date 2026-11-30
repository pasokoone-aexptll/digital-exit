-- P-07: 招待。鍵と中身は DB の外へ保存しない。
create or replace function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000,"command_lifetime_seconds":600,"command_rate_window_seconds":60,"command_rate_limit":120,"name_min":1,"name_max":10,"image_min_bytes":1,"image_max_bytes":2097152,"icon_upload_seconds":86400,"invite_days":7,"invite_weekly_limit":10,"invite_policy_max":1000}'::jsonb;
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
 ('invite_revoke','active',true,array['id']);
$$;


create table private.invite_policies (
 person_id uuid primary key references private.members(id),
 weekly_limit integer not null default (private.constants()->>'invite_weekly_limit')::int
  check (weekly_limit between 0 and (private.constants()->>'invite_policy_max')::int),
 paused boolean not null default false
);
create table private.invitations (
 id uuid primary key,
 issuer_id uuid not null references private.members(id),
 code_hash bytea not null unique,
 key_generation integer not null check (key_generation between 1 and 255),
 token_generation bigint not null check (token_generation between 1 and 4294967295),
 created_at timestamptz not null,
 generated_at timestamptz not null,
 expires_at timestamptz not null,
 recipient_id uuid references auth.users(id) on delete set null,
 used_at timestamptz,
 revoked_at timestamptz
);
create index on private.invitations(issuer_id,created_at);
create index on private.invitations(recipient_id);
alter table private.invitations enable row level security;
alter table private.invite_policies enable row level security;
revoke all on private.invitations,private.invite_policies from public,anon,authenticated;
alter table private.commands add column invite_expires_at timestamptz,
 add column invite_key_generation integer,
 add column invite_token_generation bigint;

-- Vault の世代名を唯一の鍵の登録場所とする。秘密は戻り値に含めない。
create function private.invite_current_key() returns integer
language sql stable security definer set search_path='' as $$
 select max(pg_catalog.substring(name, '^invite_key_([0-9]+)$')::int)
 from vault.secrets where name ~ '^invite_key_([1-9]|[1-9][0-9]|1[0-9][0-9]|2[0-4][0-9]|25[0-5])$';
$$;
create function private.invite_code(invite_id uuid, key_generation integer, token_generation bigint) returns text
language plpgsql stable security definer set search_path='' as $$
declare secret bytea; input bytea; digest bytea; output text := ''; counter integer := 0; n integer; b integer;
begin
 select pg_catalog.decode(decrypted_secret,'hex') into strict secret from vault.decrypted_secrets
 where name='invite_key_'||key_generation::text;
 input := pg_catalog.convert_to('dx-invite-v1','UTF8')
  ||pg_catalog.set_byte(pg_catalog.decode('00','hex'),0,key_generation)
  ||pg_catalog.uuid_send(invite_id)
  ||pg_catalog.decode(pg_catalog.lpad(pg_catalog.to_hex(token_generation),8,'0'),'hex');
 loop
  digest := extensions.hmac(input||case when counter=0 then ''::bytea
   else pg_catalog.set_byte(pg_catalog.decode('00','hex'),0,counter) end,secret,'sha256');
  for n in 0..pg_catalog.octet_length(digest)-1 loop
   b := pg_catalog.get_byte(digest,n);
   if b<252 then
    output := output||pg_catalog.substr('0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ',b%36+1,1);
    if pg_catalog.length(output)=(private.constants()->>'invite_length')::int then return output; end if;
   end if;
  end loop;
  counter := counter+1;
 end loop;
end $$;
create function private.invite_state(invitation private.invitations, checked_at timestamptz) returns text
language sql immutable security definer set search_path='' as $$
 select case when invitation.used_at is not null then 'used' when invitation.revoked_at is not null then 'revoked'
 when checked_at>invitation.expires_at then 'expired' else 'usable' end;
$$;
create function private.invite_result(person_id uuid, result_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare i private.invitations;
begin
 select * into i from private.invitations where id=result_id and issuer_id=person_id;
 if not found then return pg_catalog.jsonb_build_object('id',result_id,'deleted',true); end if;
 if i.used_at is not null or i.revoked_at is not null then
  return pg_catalog.jsonb_build_object('id',i.id,'state',private.invite_state(i,pg_catalog.clock_timestamp()));
 end if;
 return pg_catalog.jsonb_build_object('id',i.id,'code',private.invite_code(i.id,i.key_generation,i.token_generation),'expires_at',private.utc(i.expires_at));
end $$;
create function private.invite_execute(person_id uuid, body jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare i private.invitations; policy private.invite_policies; checked_at timestamptz;
 new_id uuid; generation integer; token bigint; hash bytea;
begin
 if pg_catalog.jsonb_typeof(body) is distinct from 'object'
  or exists(select 1 from pg_catalog.jsonb_object_keys(body) k where k<>'id')
  or (body ? 'id' and (pg_catalog.jsonb_typeof(body->'id') is distinct from 'string'
   or body->>'id' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'))
 then perform private.fail('invalid_input'); end if;
 -- street_api が発行者の Auth 行をロック済み。別受付も同じ人なら直列化される。
 select * into policy from private.invite_policies where invite_policies.person_id=invite_execute.person_id for share;
 if coalesce(policy.paused,false) then perform private.fail('invite_paused'); end if;
 checked_at := pg_catalog.clock_timestamp();
 if body ? 'id' then
  select * into i from private.invitations where id=(body->>'id')::uuid and issuer_id=person_id for update;
  if not found or i.used_at is not null or i.revoked_at is not null then perform private.fail('not_found'); end if;
  new_id := i.id; token := i.token_generation+1;
 else
  if (select count(*) from private.invitations where issuer_id=person_id
   and created_at>=checked_at-pg_catalog.make_interval(days=>(private.constants()->>'invite_days')::int)
   and (revoked_at is null or used_at is not null))
   >=coalesce(policy.weekly_limit,(private.constants()->>'invite_weekly_limit')::int)
  then perform private.fail('invite_limit'); end if;
  new_id := pg_catalog.gen_random_uuid(); token := 1;
 end if;
 generation := private.invite_current_key();
 loop
  hash := extensions.digest(private.invite_code(new_id,generation,token),'sha256');
  begin
   if i.id is null then
    insert into private.invitations(id,issuer_id,code_hash,key_generation,token_generation,created_at,generated_at,expires_at)
    values(new_id,person_id,hash,generation,token,checked_at,checked_at,
     checked_at+pg_catalog.make_interval(days=>(private.constants()->>'invite_days')::int));
   else
    update private.invitations set id=new_id,code_hash=hash,key_generation=generation,token_generation=token,
     generated_at=checked_at,expires_at=checked_at+pg_catalog.make_interval(days=>(private.constants()->>'invite_days')::int)
     where id=i.id;
    -- 衝突時の ID 作り直しでも、過去の受付は同じ招待を指し続ける。
    if new_id<>i.id then update private.commands set result=new_id where kind='invite_create' and result=i.id; end if;
   end if;
   return new_id;
  exception when unique_violation then new_id := pg_catalog.gen_random_uuid();
  end;
 end loop;
end $$;
create or replace function private.command_handlers()
returns table(kind text, execute_function regproc, result_function regproc)
language sql immutable security definer set search_path='' as $$
 select k,case when k='invite_create' then 'private.invite_execute'::regproc end,
 case when k='invite_create' then 'private.invite_result'::regproc end
 from pg_catalog.unnest(array['invite_create','chat_send','pin_create','pin_edit','pin_delete','pin_attend','sticker_create']) k;
$$;
create function private.invite_dispatch(person_id uuid, operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare i private.invitations; policy private.invite_policies; checked_at timestamptz:=pg_catalog.clock_timestamp();
 current_invite jsonb; history jsonb; remaining integer; weekly_limit integer;
begin
 if operation='invite_revoke' then
  if pg_catalog.jsonb_typeof(payload->'id') is distinct from 'string'
   or payload->>'id' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  then perform private.fail('invalid_input'); end if;
  select * into i from private.invitations where id=(payload->>'id')::uuid and issuer_id=person_id for update;
  if not found then perform private.fail('not_found'); end if;
  if i.used_at is not null then perform private.fail('invalid_input'); end if;
  update private.invitations set revoked_at=coalesce(revoked_at,checked_at) where id=i.id;
  return '{"revoked":true}'::jsonb;
 end if;
 select * into policy from private.invite_policies where invite_policies.person_id=invite_dispatch.person_id;
 weekly_limit := coalesce(policy.weekly_limit,(private.constants()->>'invite_weekly_limit')::int);
 select greatest(0,weekly_limit-count(*)::int) into remaining from private.invitations
 where issuer_id=person_id and created_at>=checked_at-pg_catalog.make_interval(days=>(private.constants()->>'invite_days')::int)
 and (revoked_at is null or used_at is not null);
 select private.invite_result(person_id,id) into current_invite from private.invitations
 where issuer_id=person_id and private.invite_state(invitations,checked_at)='usable'
 order by generated_at desc,id desc limit 1;
 select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',x.id,'created_at',private.utc(x.created_at),
  'expires_at',private.utc(x.expires_at),'state',private.invite_state(x,checked_at),
  'recipient',pg_catalog.jsonb_build_object('id',m.id,'name',p.name,'avatar_path',p.avatar_path,'avatar_version',private.utc(p.avatar_version)))
  order by x.created_at desc,x.id desc),'[]'::jsonb) into history
 from private.invitations x left join private.members m on m.id=x.recipient_id and m.withdrawn_at is null
 left join private.profiles p on p.id=m.id where x.issuer_id=person_id;
 return pg_catalog.jsonb_build_object('current',current_invite,'remaining',remaining,'weekly_limit',weekly_limit,
  'paused',coalesce(policy.paused,false),'history',history);
end $$;
create or replace function private.invite_validate(person_id uuid, code text) returns boolean
language plpgsql security definer set search_path='' as $$
declare i private.invitations;
begin
 select * into i from private.invitations where code_hash=extensions.digest(code,'sha256') for update;
 if not found or private.invite_state(i,pg_catalog.clock_timestamp())<>'usable' then return false; end if;
 -- 停止・退会の更新と競合した場合は、確定した会員状態で判定する。
 perform 1 from private.members where id=i.issuer_id and suspended_at is null and withdrawn_at is null for share;
 if not found then return false; end if;
 update private.invitations set recipient_id=person_id,used_at=pg_catalog.clock_timestamp() where id=i.id;
 return true;
end $$;
create or replace function private.command_dispatch(person_id uuid, operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare command private.commands; handler regproc; command_id uuid; computed_hash bytea;
 checked_at timestamptz; result_id uuid;
begin
 if operation = 'command_prepare' then
  if pg_catalog.jsonb_typeof(payload->'kind') is distinct from 'string'
   or not exists(select 1 from private.command_handlers() h where h.kind = payload->>'kind')
  then perform private.fail('invalid_input'); end if;
  -- 入口が Auth 行をロック済み。同じ人の全種類の受付数をまとめて数える。
  checked_at := pg_catalog.clock_timestamp();
  if (select count(*) from private.rate_counters r where r.person_id = command_dispatch.person_id
   and r.kind = 'command_prepare' and r.created_at > checked_at - pg_catalog.make_interval(secs => (private.constants()->>'command_rate_window_seconds')::int))
   >= (private.constants()->>'command_rate_limit')::int then perform private.fail('rate_limited'); end if;
  insert into private.commands(person_id,kind,accept_until) values
   (person_id,payload->>'kind',checked_at + pg_catalog.make_interval(secs => (private.constants()->>'command_lifetime_seconds')::int)) returning * into command;
  insert into private.rate_counters values(person_id,'command_prepare',checked_at);
  return pg_catalog.jsonb_build_object('id',command.id,'accept_until',private.utc(command.accept_until));
 end if;
 if pg_catalog.jsonb_typeof(payload->'id') is distinct from 'string'
  or payload->>'id' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
 then perform private.fail('invalid_input'); end if;
 command_id := (payload->>'id')::uuid;
 if operation = 'command_execute' and pg_catalog.jsonb_typeof(payload->'body') is distinct from 'object'
 then perform private.fail('invalid_input'); end if;
 select * into command from private.commands c
 where c.id = command_id and c.person_id = command_dispatch.person_id for update;
 if not found then perform private.fail('not_found'); end if;
 checked_at := pg_catalog.clock_timestamp();
 if operation = 'command_status' then
  return pg_catalog.jsonb_build_object('completed',command.completed_at is not null,
   'result',case when command.completed_at is not null then private.command_result(person_id,command) else null end,
   'expired',checked_at > command.accept_until,'canceled',command.canceled_at is not null);
 elsif operation = 'command_cancel' then
  if command.completed_at is not null then
   return pg_catalog.jsonb_build_object('completed',true,'result',private.command_result(person_id,command));
  end if;
  update private.commands c set canceled_at = coalesce(c.canceled_at,checked_at) where c.id = command.id;
  return '{"completed":false,"canceled":true}'::jsonb;
 end if;
 computed_hash := extensions.digest((payload->'body')::text,'sha256');
 if command.completed_at is not null then
  if command.body_hash <> computed_hash then perform private.fail('body_mismatch'); end if;
  return private.command_result(person_id,command);
 end if;
 if command.canceled_at is not null or checked_at > command.accept_until then perform private.fail('attempt_expired'); end if;
 select execute_function into handler from private.command_handlers() where kind = command.kind;
 if handler is null then perform private.fail('request_failed'); end if;
 execute pg_catalog.format('select %s($1,$2)',handler) into result_id using person_id,payload->'body';
 if result_id is null then perform private.fail('request_failed'); end if;
 update private.commands c set body_hash = computed_hash, result = result_id,
  completed_at = pg_catalog.clock_timestamp(),
  invite_expires_at = case when command.kind='invite_create' then (select i.expires_at from private.invitations i where i.id=result_id) end,
  invite_key_generation = case when command.kind='invite_create' then (select i.key_generation from private.invitations i where i.id=result_id) end,
  invite_token_generation = case when command.kind='invite_create' then (select i.token_generation from private.invitations i where i.id=result_id) end
  where c.id = command.id returning * into command;
 return private.command_result(person_id,command);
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
 if operation = 'invite_accept' and not (access->>'consented')::boolean then perform private.fail('membership_required'); end if;
 if operation = 'consent_decline' and access->>'status' <> 'unregistered' then perform private.fail('membership_required'); end if;
 if payload is null or jsonb_typeof(payload) <> 'object' or octet_length(payload::text) > (private.constants()->>'payload_bytes')::int
 then perform private.fail('invalid_input'); end if;
 if exists(select 1 from jsonb_object_keys(payload) k where not k = any(op.keys)) then perform private.fail('invalid_input'); end if;
 case operation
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
 return result || jsonb_build_object('server_time',private.utc(clock_timestamp()));
exception when sqlstate 'PT401' or sqlstate 'PT403' or sqlstate 'PT404' or sqlstate 'PT409' or sqlstate 'PT422' or sqlstate 'PT429' then raise;
 when others then
  -- 中身・個人情報は記録しない。
  raise log 'street_api request_failed SQLSTATE=%', sqlstate;
  perform private.fail('request_failed');
end $$;
revoke all on function public.street_api(text,jsonb) from public, anon, authenticated;
grant execute on function public.street_api(text,jsonb) to anon, authenticated;