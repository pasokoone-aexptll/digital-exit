-- 本文の端にある禁止制御文字も拒否。日付変換を作成と削除で共用する。
create function private.pin_day(at_time timestamptz) returns date
language sql immutable security definer set search_path='' as $$ select (at_time at time zone 'Asia/Tokyo')::date; $$;
revoke all on function private.pin_day(timestamptz) from public,anon,authenticated;
create or replace function private.pin_body(value jsonb) returns text
language plpgsql volatile security definer set search_path='' as $$
declare body text;
begin
 if pg_catalog.jsonb_typeof(value) is distinct from 'string' then perform private.fail('invalid_input'); end if;
 body:=value#>>'{}';
 if body ~ U&'[\0001-\0008\000B-\001F\007F-\009F]' then perform private.fail('invalid_input'); end if;
 body:=private.name_trim(body);
 if pg_catalog.char_length(body) not between (private.constants()->>'pin_body_min')::int and (private.constants()->>'pin_body_max')::int then perform private.fail('invalid_input'); end if;
 if private.content_blocked(body) then perform private.fail('content_blocked'); end if;
 return body;
end $$;
create or replace function private.pin_write(actor uuid,operation text,payload jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare p private.pins; previous private.pins; target uuid; street uuid; c jsonb:=private.constants(); allowed text[];
 duration bigint; cap bigint; t timestamptz; today date; current_state text; a private.attendances; changed boolean;
begin
 allowed:=case operation when 'pin_create' then array['body','duration_min','place','recruiting','capacity']
 when 'pin_edit' then array['id','version','body','place','recruiting','capacity'] when 'pin_delete' then array['id'] else array['id','action'] end;
 if pg_catalog.jsonb_typeof(payload) is distinct from 'object' or exists(select 1 from pg_catalog.jsonb_object_keys(payload) k where not k=any(allowed)) then perform private.fail('invalid_input'); end if;
 if operation<>'pin_create' then
  target:=private.input_uuid(payload,'id');
  select * into p from private.pins where id=target for update;
  if p.id is null or not private.visible_domain(actor,p.street_id,p.host_id) or private.blocked(actor,p.host_id)
   or (operation in ('pin_edit','pin_delete') and p.host_id<>actor) then perform private.fail('not_found'); end if;
  if operation<>'pin_delete' and not private.pin_visible(actor,p) then perform private.fail('not_found'); end if;
 end if;
 t:=pg_catalog.clock_timestamp(); today:=private.pin_day(t);
 if operation='pin_delete' then
  if p.deleted_at is null then
   perform private.pin_clear(p.id,'pin_deleted');
   update private.pins set deleted_at=t,deleted_reason='host' where id=p.id;
   update private.pin_daily_counts set count=count-1 where person_id=actor and day=private.pin_day(p.created_at);
  end if;
  return p.id;
 end if;
 if operation='pin_attend' then
  if not p.recruiting then perform private.fail('not_recruiting'); end if;
  if p.host_id=actor then perform private.fail('own_pin'); end if;
  if pg_catalog.jsonb_typeof(payload->'action') is distinct from 'string' or payload->>'action' not in ('join','cancel','arrive','leave') then perform private.fail('invalid_input'); end if;
  select state into current_state from private.attendances where pin_id=p.id and person_id=actor;
  if (payload->>'action'='join' and current_state='planned') or (payload->>'action'='arrive' and current_state='arrived')
   or (payload->>'action' in ('cancel','leave') and current_state is null) then return p.id; end if;
  case payload->>'action'
   when 'join' then
    if current_state is not null then perform private.fail('invalid_input'); end if;
    if p.capacity is not null and (select count(*)+1 from private.attendances where pin_id=p.id)>=p.capacity then perform private.fail('full'); end if;
    insert into private.attendances(pin_id,person_id,state,joined_at) values(p.id,actor,'planned',t);
    perform private.notification_create(p.host_id,'pin_joined',p.id,actor);
   when 'arrive' then
    if current_state is distinct from 'planned' then perform private.fail('invalid_input'); end if;
    update private.attendances set state='arrived' where pin_id=p.id and person_id=actor;
   else
    if current_state is distinct from (case payload->>'action' when 'cancel' then 'planned' else 'arrived' end) then perform private.fail('invalid_input'); end if;
    delete from private.attendances where pin_id=p.id and person_id=actor;
  end case;
  return p.id;
 end if;
 if private.account_access(actor)->>'restricted_until' is not null then perform private.fail('posting_restricted'); end if;
 previous:=p;
 if operation='pin_create' then
  select id into strict street from private.streets s where private.visible_domain(actor,s.id);
  p.host_id:=actor; p.street_id:=street;
  if not(payload ?& array['body','duration_min','place','recruiting']) then perform private.fail('invalid_input'); end if;
  duration:=private.input_integer(payload,'duration_min');
  if not (c->'pin_durations_min' @> pg_catalog.to_jsonb(duration)) then perform private.fail('invalid_input'); end if;
 else
  if private.input_integer(payload,'version')<>p.version then perform private.fail('version_conflict'); end if;
 end if;
 if payload ? 'body' then p.body:=private.pin_body(payload->'body'); end if;
 if payload ? 'place' then p.place:=private.pin_place(p.street_id,payload->'place'); end if;
 if payload ? 'recruiting' then
  if pg_catalog.jsonb_typeof(payload->'recruiting') is distinct from 'boolean' then perform private.fail('invalid_input'); end if;
  p.recruiting:=(payload->>'recruiting')::boolean;
 end if;
 if payload ? 'capacity' then
  if not p.recruiting then perform private.fail('invalid_input'); end if;
  if payload->'capacity'='null'::jsonb then p.capacity:=null;
  else cap:=private.input_integer(payload,'capacity');
   if cap not between (c->>'pin_capacity_min')::int and (c->>'pin_capacity_max')::int then perform private.fail('invalid_input'); end if;
   p.capacity:=cap;
  end if;
 end if;
 if not p.recruiting then p.capacity:=null; end if;
 -- 同じホストの操作は street_api の auth.users ロックで直列化済み。
 if operation='pin_create' then
  if coalesce((select count from private.pin_daily_counts where person_id=actor and day=today),0)>=(c->>'pin_daily_limit')::int then perform private.fail('daily_limit'); end if;
  if (select count(*) from private.pins where host_id=actor and deleted_at is null and expires_at>t)>=(c->>'pin_active_limit')::int then perform private.fail('active_limit'); end if;
 end if;
 if p.recruiting and not coalesce(previous.recruiting,false) and
 (select count(*) from private.pins where host_id=actor and recruiting and deleted_at is null and expires_at>t and id is distinct from p.id)>=(c->>'pin_recruit_limit')::int then perform private.fail('recruit_limit'); end if;
 if operation='pin_create' then
  insert into private.pins(host_id,street_id,body,place,recruiting,capacity,created_at,expires_at)
  values(actor,p.street_id,p.body,p.place,p.recruiting,p.capacity,t,t+duration*interval '1 minute') returning id into target;
  insert into private.pin_daily_counts values(actor,today,1) on conflict(person_id,day) do update set count=private.pin_daily_counts.count+1;
  return target;
 end if;
 update private.pins set body=p.body,place=p.place,recruiting=p.recruiting,capacity=p.capacity,version=version+1 where id=p.id;
 if previous.recruiting and not p.recruiting then perform private.pin_clear(p.id,'pin_ended');
 else
  if p.capacity is not null then
   for a in select * from private.attendances where pin_id=p.id order by joined_at,id offset (p.capacity-1) loop
    delete from private.attendances where id=a.id;
    perform private.notification_create(a.person_id,'pin_removed',p.id);
   end loop;
  end if;
  changed:=p.body is distinct from previous.body or p.place is distinct from previous.place or p.capacity is distinct from previous.capacity;
  if changed then
   for a in select * from private.attendances where pin_id=p.id loop perform private.notification_create(a.person_id,'pin_changed',p.id); end loop;
  end if;
 end if;
 return p.id;
end $$;
