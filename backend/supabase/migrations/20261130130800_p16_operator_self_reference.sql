-- 禁止語・規約操作では target_id に操作者本人を保存しているため、これも退会時に消す。
-- 退会の操作名と運営記録の列を区別する。
create or replace function private.withdraw_dispatch(person uuid,operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare w private.withdraw_tickets; p private.pins; v uuid; t timestamptz:=pg_catalog.clock_timestamp();
begin
 if operation='withdraw_prepare' then
  insert into private.withdraw_tickets values(person,pg_catalog.gen_random_uuid(),t+pg_catalog.make_interval(secs=>(private.constants()->>'withdraw_ticket_seconds')::int))
  on conflict(person_id) do update set ticket=excluded.ticket,expires_at=excluded.expires_at returning * into w;
  return pg_catalog.jsonb_build_object('ticket',w.ticket,'expires_at',private.utc(w.expires_at));
 end if;
 select * into w from private.withdraw_tickets where person_id=person and ticket=private.input_uuid(payload,'ticket') for update;
 if not found then perform private.fail('not_found'); end if;
 if w.expires_at<=t then perform private.fail('attempt_expired'); end if;
 update private.members set withdrawn_at=coalesce(withdrawn_at,t) where id=person;
 for v in select id from private.visits where person_id=person and state='active' order by id for update loop
  perform private.visit_finish(v,'withdrawn');
 end loop;
 for p in select * from private.pins where host_id=person order by id for update loop
  if p.deleted_at is null then
   update private.pins set deleted_at=t,deleted_reason='withdrawn',version=version+1 where id=p.id;
   perform private.pin_clear(p.id,'pin_deleted');
  end if;
 end loop;
 delete from private.attendances where person_id=person;
 update private.messages set deleted_at=coalesce(deleted_at,t) where author_id=person;
 update private.profiles set name=null,name_normalized=null,avatar_hidden=true where id=person;
 update private.street_icons set published=false,hidden=true where owner_id=person;
 delete from private.blocks where blocker_id=person or blocked_id=person;
 delete from private.notifications where recipient_id=person;
 perform private.member_push_clear(person);
 delete from private.invitations where issuer_id=person;
 update private.invitations set recipient_id=null where recipient_id=person;
 delete from private.restrictions where id=person;
 delete from private.rate_counters where person_id=person;
 delete from private.pin_daily_counts where person_id=person;
 delete from private.mention_notices where sender_id=person or recipient_id=person;
 delete from private.commands where person_id=person;
 delete from private.reports where reporter_id=person or target_owner_id=person;
 update private.operator_log set operator_id=null where operator_id=person;
 -- target_id は街・PIN・通報も指す。人を対象にした操作だけを匿名化する。
 update private.operator_log l set target_id=null where l.target_id=person
 and l.operation in ('op_member_suspend','op_member_restrict','op_invite_policy','op_filter_words_set','op_policy_raise');
 insert into private.withdrawals(person_id,stage) values(person,'data') on conflict do nothing;
 delete from private.withdraw_tickets where person_id=person;
 return '{"withdrawn":true}'::jsonb;
end $$;
