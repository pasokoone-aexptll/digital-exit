-- P-05: 適用後の検証で見つかったローカル変数の修飾を修正。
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
  completed_at = pg_catalog.clock_timestamp() where c.id = command.id returning * into command;
 return private.command_result(person_id,command);
end $$;
