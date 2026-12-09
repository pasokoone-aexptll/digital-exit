-- P-18 回し直し2: 名前の一意性を会員の分け方と一致させる。
alter table private.members add constraint members_id_review_key unique(id,review);
alter table private.profiles add column review boolean;
update private.profiles p set review=m.review from private.members m where m.id=p.id;
alter table private.profiles alter column review set not null;
alter table private.profiles drop constraint profiles_name_normalized_key;
alter table private.profiles add constraint profiles_review_name_key unique(review,name_normalized);
alter table private.profiles add constraint profiles_member_review_fkey
 foreign key(id,review) references private.members(id,review) on update cascade;
-- 既存のすべての作成経路（見本・運営・profile_save）で会員の値を使う。
create function private.profile_review() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 select m.review into new.review from private.members m where m.id=new.id;
 return new;
end $$;
create trigger profile_review before insert or update of id on private.profiles
 for each row execute function private.profile_review();
revoke all on function private.profile_review() from public,anon,authenticated;

create or replace function private.chat_json(viewer uuid,m private.messages) returns jsonb
language sql volatile security definer set search_path='' as $$
 select pg_catalog.jsonb_build_object('id',m.id,'kind',m.kind,'author',private.pin_person(m.author_id),
 'level_since',private.utc(private.chat_level(m.author_id)),'body',m.body,
 'mentions',coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('person',case when target.withdrawn_at is null and target.suspended_at is null
 and private.visible_domain(viewer,null,target.id) and not private.blocked(viewer,target.id)
 then private.pin_person(target.id) else null end,
 'name_at_send',case when target.id is not null and target.withdrawn_at is null then x->'name_at_send' else null end) order by n)
 from pg_catalog.jsonb_array_elements(m.mentions) with ordinality a(x,n) left join private.members target on target.id=(x->>'id')::uuid),'[]'::jsonb),
 'mine',m.author_id=viewer,'created_at',private.utc(m.created_at));
$$;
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
 -- 通報で保存中の投稿も含め、本文・順番・ほかの相手は保持する。
 update private.messages m set mentions=(
  select pg_catalog.jsonb_agg(case when x->>'id'=person::text
   then pg_catalog.jsonb_build_object('id',null,'name_at_send',null) else x end order by n)
  from pg_catalog.jsonb_array_elements(m.mentions) with ordinality a(x,n))
 where m.mentions @> pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('id',person));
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

-- 適用前に退会済み（会員の行を削除済みの場合も含む）の相手も消す。
update private.messages m set mentions=(
 select pg_catalog.jsonb_agg(case when x->>'id' is not null and not exists(
  select 1 from private.members target where target.id=(x->>'id')::uuid and target.withdrawn_at is null)
  then pg_catalog.jsonb_build_object('id',null,'name_at_send',null) else x end order by n)
 from pg_catalog.jsonb_array_elements(m.mentions) with ordinality a(x,n))
where exists(select 1 from pg_catalog.jsonb_array_elements(m.mentions) a(x)
 where x->>'id' is not null and not exists(select 1 from private.members target
 where target.id=(x->>'id')::uuid and target.withdrawn_at is null));
