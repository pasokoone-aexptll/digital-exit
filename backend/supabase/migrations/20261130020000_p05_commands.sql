-- P-05: 操作の受付。種類別処理は後の段で登録する。
create or replace function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000,"command_lifetime_seconds":600,"command_rate_window_seconds":60,"command_rate_limit":120}'::jsonb;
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
 ('command_cancel','active',true,array['id']);
$$;

-- 実行関数 (人 uuid, body jsonb) -> 結果 ID uuid、
-- 再構成関数 (人 uuid, 結果 ID uuid) -> 現在の結果 jsonb。
-- 関数名はクライアントから受け取らず、この対応だけで決める。
create function private.command_handlers()
returns table(kind text, execute_function regproc, result_function regproc)
language sql immutable security definer set search_path = '' as $$
 select k, null::regproc, null::regproc from unnest(array[
 'invite_create','chat_send','pin_create','pin_edit','pin_delete','pin_attend','sticker_create']) k;
$$;
create table private.commands (
 id uuid primary key default gen_random_uuid(),
 person_id uuid not null references private.members(id),
 kind text not null,
 accept_until timestamptz not null,
 body_hash bytea,
 result uuid,
 completed_at timestamptz,
 canceled_at timestamptz,
 check ((completed_at is null and result is null and body_hash is null)
     or (completed_at is not null and result is not null and body_hash is not null and canceled_at is null))
);
create index on private.commands(person_id);
create index on private.commands(accept_until);
create table private.rate_counters (
 person_id uuid not null references private.members(id),
 kind text not null,
 created_at timestamptz not null
);
create index on private.rate_counters(person_id,kind,created_at);
alter table private.commands enable row level security;
alter table private.rate_counters enable row level security;
revoke all on private.commands, private.rate_counters from public, anon, authenticated;

create function private.command_result(person_id uuid, command private.commands) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare handler regproc; result jsonb;
begin
 select result_function into handler from private.command_handlers() where kind = command.kind;
 if handler is null then perform private.fail('request_failed'); end if;
 execute pg_catalog.format('select %s($1,$2)',handler) into result using person_id,command.result;
 if result is null or pg_catalog.jsonb_typeof(result) <> 'object' then perform private.fail('request_failed'); end if;
 return result;
end $$;

create function private.command_dispatch(person_id uuid, operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare command private.commands; handler regproc; command_id uuid; body_hash bytea;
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
 body_hash := extensions.digest((payload->'body')::text,'sha256');
 if command.completed_at is not null then
  if command.body_hash <> body_hash then perform private.fail('body_mismatch'); end if;
  return private.command_result(person_id,command);
 end if;
 if command.canceled_at is not null or checked_at > command.accept_until then perform private.fail('attempt_expired'); end if;
 select execute_function into handler from private.command_handlers() where kind = command.kind;
 if handler is null then perform private.fail('request_failed'); end if;
 execute pg_catalog.format('select %s($1,$2)',handler) into result_id using person_id,payload->'body';
 if result_id is null then perform private.fail('request_failed'); end if;
 update private.commands c set body_hash = command_dispatch.body_hash, result = result_id,
  completed_at = pg_catalog.clock_timestamp() where c.id = command.id returning * into command;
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
 if op.audience = 'active' and access->>'status' <> 'active' then perform private.fail('membership_required'); end if;
 if operation = 'invite_accept' and not (access->>'consented')::boolean then perform private.fail('membership_required'); end if;
 if operation = 'consent_decline' and access->>'status' <> 'unregistered' then perform private.fail('membership_required'); end if;
 if payload is null or jsonb_typeof(payload) <> 'object' or octet_length(payload::text) > (private.constants()->>'payload_bytes')::int
 then perform private.fail('invalid_input'); end if;
 if exists(select 1 from jsonb_object_keys(payload) k where not k = any(op.keys)) then perform private.fail('invalid_input'); end if;
 case operation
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
  if access->>'status' = 'unregistered' then perform private.fail('invalid_input'); end if;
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

