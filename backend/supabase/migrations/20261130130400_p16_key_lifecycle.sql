-- Vault の管理列を書き換えずに、鍵の運用時刻を業務スキーマで管理する。
alter table private.invite_key_retirement alter column retired_at drop not null,
 add column activated_at timestamptz not null default pg_catalog.clock_timestamp();
create or replace function private.rotate_invite_key() returns void
language plpgsql security definer set search_path='' as $$
declare current_key integer; old_key vault.secrets; new_id uuid; activated timestamptz; t timestamptz:=pg_catalog.clock_timestamp();
begin
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('invite_key_rotation',0));
 insert into private.invite_key_retirement(secret_id,activated_at)
 select id,created_at from vault.secrets where name ~ '^invite_key_[0-9]+$' on conflict do nothing;
 current_key:=private.invite_current_key();
 select * into old_key from vault.secrets where name='invite_key_'||current_key::text;
 select activated_at into activated from private.invite_key_retirement where secret_id=old_key.id;
 if current_key is null or activated<=t-pg_catalog.make_interval(years=>(private.constants()->>'key_years')::int) then
  if current_key=255 then raise exception 'invite_key_generation_exhausted'; end if;
  new_id:=vault.create_secret(pg_catalog.encode(extensions.gen_random_bytes(32),'hex'),'invite_key_'||coalesce(current_key+1,1)::text);
  insert into private.invite_key_retirement(secret_id,activated_at) values(new_id,t);
  update private.invite_key_retirement set retired_at=t where secret_id=old_key.id;
 end if;
 delete from vault.secrets s using private.invite_key_retirement r where s.id=r.secret_id
 and r.retired_at<=t-pg_catalog.make_interval(days=>(private.constants()->>'key_overlap_days')::int);
end $$;
