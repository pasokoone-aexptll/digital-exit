-- P-12: 元の PIN 清掃後にもブロックによる削除を可能にする。
-- PIN が清掃された後もブロック時の対象を判定する。本文の写しは持たない。
alter table private.notifications add column pin_host_id uuid references private.members(id);
update private.notifications n set pin_host_id=p.host_id from private.pins p where p.id=n.pin_id;
create index on private.notifications(pin_host_id);
create or replace function private.notification_create(recipient uuid, kind text, pin uuid default null, person uuid default null, message uuid default null) returns uuid
language plpgsql security definer set search_path='' as $$
declare result uuid; host uuid;
begin
 if kind is null or kind not in ('pin_joined','pin_changed','pin_deleted','pin_ended','pin_removed','mention','report_handled') then
  perform private.fail('invalid_input');
 end if;
 -- PIN の操作と同じ順番でロックし、未了解の置換を直列化する。
 if pin is not null then select host_id into host from private.pins where id=pin for update; end if;
 if private.blocked(recipient,person) or private.blocked(recipient,host) then return null; end if;
 if kind='pin_changed' then
  delete from private.notifications n where n.recipient_id=recipient and n.pin_id=pin and n.kind='pin_changed' and n.acknowledged_at is null;
 end if;
 insert into private.notifications(recipient_id,kind,pin_id,person_id,message_id,pin_host_id)
 values(recipient,kind,pin,person,message,host) returning id into result;
 -- この7種類はすべて §7-2 の「送る」。本文・名前・文の写しは持たない。
 insert into private.push_outbox(notification_id) values(result);
 return result;
end $$;

create or replace function private.notification_remove_between(a uuid,b uuid) returns void
language sql security definer set search_path='' as $$
 delete from private.notifications n where
 (n.recipient_id=a and (n.person_id=b or n.pin_host_id=b))
 or (n.recipient_id=b and (n.person_id=a or n.pin_host_id=a));
$$;

