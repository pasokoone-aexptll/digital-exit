-- Add Android FCM devices without changing the existing APNs RPC shape.
alter table private.push_devices add column platform text not null default 'apns'
 check (platform in ('apns','fcm'));
alter table private.push_devices drop constraint push_devices_environment_check;
alter table private.push_devices add constraint push_devices_environment_check
 check ((platform='apns' and environment in ('development','production')) or
        (platform='fcm' and environment='fcm'));
alter table private.push_devices drop constraint push_devices_token_check;
alter table private.push_devices add constraint push_devices_token_check
 check ((platform='apns' and token ~ '^[0-9a-f]+$') or
        (platform='fcm' and length(token) between 1 and 4096 and token !~ '[[:space:]]'));

create or replace function private.push_register(person uuid,session uuid,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare env text:=payload->>'environment'; tok text:=payload->>'token'; kind text;
begin
 if payload->>'action'='remove' then
  if payload ?| array['token','environment'] then perform private.fail('invalid_input'); end if;
  delete from private.push_devices where person_id=person and session_id=session;
  return '{"registered":false}'::jsonb;
 end if;
 if payload->>'action' is distinct from 'register'
 or pg_catalog.jsonb_typeof(payload->'environment') is distinct from 'string'
 or pg_catalog.jsonb_typeof(payload->'token') is distinct from 'string' then perform private.fail('invalid_input'); end if;
 kind:=case when env='fcm' then 'fcm' else 'apns' end;
 if (kind='apns' and (env not in ('development','production') or tok !~ '^[0-9A-Fa-f]+$'))
 or (kind='fcm' and (length(tok) not between 1 and 4096 or tok ~ '[[:space:]]'))
 then perform private.fail('invalid_input'); end if;
 if private.account_access(person)->>'status'<>'active' then perform private.fail('membership_required'); end if;
 insert into private.push_devices(person_id,session_id,environment,token,platform)
 values(person,session,env,case when kind='apns' then pg_catalog.lower(tok) else tok end,kind)
 on conflict(session_id) do update set environment=excluded.environment,token=excluded.token,platform=excluded.platform
 where private.push_devices.person_id=person;
 return '{"registered":true}'::jsonb;
end $$;
