-- P-10: 運営と招待の既存の応答も審査領域を越えない。
create or replace function private.operator_require(person_id uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 if exists(select 1 from private.members where id=person_id and review) then perform private.fail('not_found'); end if;
 if private.account_access(person_id)->>'status'<>'active' then perform private.fail('membership_required'); end if;
 if not exists(select 1 from private.members where id=person_id and operator) then perform private.fail('operator_required'); end if;
end $$;

create or replace function private.invite_dispatch(person_id uuid, operation text, payload jsonb) returns jsonb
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
 from private.invitations x left join private.members m on m.id=x.recipient_id and m.withdrawn_at is null and private.visible_domain(person_id,null,m.id)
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
 if exists(select 1 from private.members m where m.id=i.issuer_id and m.review) then perform private.fail('not_found'); end if;
 -- 停止・退会の更新と競合した場合は、確定した会員状態で判定する。
 perform 1 from private.members where id=i.issuer_id and suspended_at is null and withdrawn_at is null for share;
 if not found then return false; end if;
 update private.invitations set recipient_id=person_id,used_at=pg_catalog.clock_timestamp() where id=i.id;
 return true;
end $$;
