-- P-12: お知らせの了解で既存行の所有者を確認する。
create or replace function private.notification_dispatch(viewer uuid,operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare target uuid; recipient uuid; answer jsonb;
begin
 if operation='notification_ack' then
  target:=private.input_uuid(payload,'id');
  -- 今ある他人の行だけ拒否する。削除済みは再送を成功させる。
  select n.recipient_id into recipient from private.notifications n
  where n.id=target for update;
  if found and recipient<>viewer then perform private.fail('not_found'); end if;
  update private.notifications set acknowledged_at=pg_catalog.clock_timestamp()
  where id=target and recipient_id=viewer and acknowledged_at is null;
  return '{"acked":true}'::jsonb;
 end if;
 select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
  'id',n.id,'kind',n.kind,'created_at',private.utc(n.created_at),'pin_id',n.pin_id,
  'pin_body',case when private.pin_visible(viewer,p) then p.body end,
  'actor',case when n.person_id is not null then private.pin_person(n.person_id) end,
  'message_id',case when m.deleted_at is null
   and m.created_at>pg_catalog.clock_timestamp()-pg_catalog.make_interval(hours=>(private.constants()->>'message_hours')::int)
   and private.visible_domain(viewer,m.street_id,m.author_id) and not private.blocked(viewer,m.author_id) then m.id end
 ) order by n.created_at desc,n.id),'[]'::jsonb) into answer
 from private.notifications n left join private.pins p on p.id=n.pin_id left join private.messages m on m.id=n.message_id
 where n.recipient_id=viewer and private.notification_active(n,pg_catalog.clock_timestamp());
 return pg_catalog.jsonb_build_object('items',answer);
end $$;
