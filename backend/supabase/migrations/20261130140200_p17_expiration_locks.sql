-- 清掃・業務操作が更新中の期限は次回に回し、送信側は行ロックを待たない。
create or replace function private.signal_flush() returns void
language plpgsql security definer set search_path='' as $$
declare r record; answer jsonb; previous jsonb; person uuid;
 gap interval:=pg_catalog.make_interval(secs=>(private.constants()->>'signal_seconds')::int);
begin
 if not pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended('private.signal_flush',0)) then return; end if;
 -- 業務の行をロックしない。送信処理が業務操作のロックを待つこともない。
 with expired as (delete from private.signal_expirations where (source,id) in (
  select source,id from private.signal_expirations where due_at<=pg_catalog.clock_timestamp() for update skip locked
 ) returning topic,what)
 insert into private.signal_events(topic,what) select topic,what from expired;
 for r in with consumed as (delete from private.signal_events returning topic,what)
  select distinct topic,what from consumed order by topic,what loop
  if r.what='account' then
   person:=pg_catalog.substr(r.topic,6)::uuid;
   if not exists(select 1 from auth.users where id=person) then continue; end if;
   answer:=private.account_access(person);
   select a.answer into previous from private.signal_accounts a where id=person;
   insert into private.signal_accounts values(person,answer) on conflict(id) do update set answer=excluded.answer;
   if answer is not distinct from previous then continue; end if;
  end if;
  insert into private.signal_pending(topic,what) values(r.topic,r.what)
   on conflict(topic,what) do update set dirty=true;
 end loop;
 for r in select * from private.signal_pending where dirty
  and (last_sent_at is null or last_sent_at<=pg_catalog.clock_timestamp()-gap) order by topic,what loop
  begin
   perform private.signal_send(r.topic,r.what);
  exception when others then null;
  end;
  -- 失敗も1回として扱う。合図に再送保証はない。
  update private.signal_pending set dirty=false,last_sent_at=pg_catalog.clock_timestamp() where topic=r.topic and what=r.what;
 end loop;
 delete from private.signal_accounts a where not exists(select 1 from auth.users u where u.id=a.id);
 delete from private.signal_pending where not dirty and last_sent_at<=pg_catalog.clock_timestamp()-gap;
end $$;

