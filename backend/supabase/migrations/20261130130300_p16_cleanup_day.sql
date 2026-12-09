-- 日付変換の前に時刻から保存期間を引く。
create or replace function private.cleanup() returns void
language plpgsql security definer set search_path='' as $$
declare t timestamptz:=pg_catalog.clock_timestamp(); c jsonb:=private.constants(); v record;
 grace interval:=pg_catalog.make_interval(hours=>(c->>'cleanup_hours')::int);
begin
 -- Auth → 滞在の順で通常操作と同じロックを取る。
 for v in select person_id,id from private.visits where state='active' and expires_at<=t order by person_id loop
  perform 1 from auth.users where id=v.person_id for update;
  if exists(select 1 from private.visits where id=v.id and state='active' and expires_at<=t) then
   perform private.visit_finish(v.id,'expired');
  end if;
 end loop;
 perform private.pin_expire();
 delete from private.presence where expires_at<=t;
 delete from private.reports where resolved_at<=t-pg_catalog.make_interval(days=>(c->>'report_closed_days')::int)
 or created_at<=t-pg_catalog.make_interval(days=>(c->>'report_max_days')::int);
 delete from private.messages m where least(m.deleted_at,m.created_at+pg_catalog.make_interval(hours=>(c->>'message_hours')::int))<=t-grace
 and not private.report_retains('message',m.id);
 delete from private.pins p where least(p.deleted_at,p.expires_at)<=t-grace and not private.report_retains('pin',p.id);
 delete from private.notifications n where not private.notification_active(n,t);
 delete from private.push_outbox where finished_at<=t-pg_catalog.make_interval(days=>(c->>'push_history_days')::int);
 delete from private.checkin_attempts where accept_until<=t-grace;
 delete from private.commands where accept_until<=t-grace;
 delete from private.visits where ended_at<=t-grace;
 delete from private.operator_log where created_at<=t-pg_catalog.make_interval(days=>(c->>'operator_history_days')::int);
 delete from private.rate_counters where created_at<=t-pg_catalog.make_interval(days=>(c->>'counter_days')::int);
 delete from private.pin_daily_counts where day<((t-pg_catalog.make_interval(days=>(c->>'counter_days')::int)) at time zone 'Asia/Tokyo')::date;
 delete from private.mention_notices where notified_at<=t-pg_catalog.make_interval(days=>(c->>'counter_days')::int);
 delete from private.withdraw_tickets where expires_at<=t-grace;
 -- 会員化との競争は Auth ロック後に再検査。後始末中はログイン操作も拒む。
 for v in select id from auth.users where coalesce(last_sign_in_at,created_at)<=t-pg_catalog.make_interval(days=>(c->>'unregistered_days')::int) order by id for update loop
  if not exists(select 1 from private.members where id=v.id) then
   insert into private.withdrawals(person_id,stage) values(v.id,'data') on conflict do nothing;
  end if;
 end loop;
end $$;
