-- P-10: 候補の追加だけでは5秒のまとめを作り直さない。
create or replace function private.presence_get(viewer uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare street private.streets; cached private.presence_cache; images jsonb; pending jsonb; groups jsonb:='[]';
 seed jsonb; batch jsonb; group_row jsonb; member_row jsonb; members jsonb; points jsonb;
 icon jsonb; icon_id uuid; answer jsonb:='[]'; total bigint;
 t timestamptz:=pg_catalog.statement_timestamp(); c jsonb:=private.constants();
begin
 -- 同じ街のまとめと日ごとの割り当てを直列化。auth.users の他人の行はロックしない。
 select s.* into strict street from private.streets s where private.visible_domain(viewer,s.id) for update;
 select count(*) into total from private.visits v
 where v.street_id=street.id and v.state='active' and v.expires_at>t and private.visible_domain(viewer,v.street_id,v.person_id);
 select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_array(i.id,i.published,i.hidden,i.path,i.published_at,m.suspended_at,m.withdrawn_at,m.review) order by i.id),'[]')
 into images from private.street_icons i join private.members m on m.id=i.owner_id where i.street_id=street.id and i.published and not i.hidden and m.suspended_at is null and m.withdrawn_at is null and private.visible_domain(viewer,i.street_id,m.id);
 select * into cached from private.presence_cache where street_id=street.id;
 if cached.street_id is null or cached.built_at+(c->>'presence_cache_seconds')::int*interval '1 second'<=t
 or not images @> cached.image_state
 or exists(
  select 1 from pg_catalog.jsonb_array_elements(cached.groups) g cross join lateral pg_catalog.jsonb_array_elements(g) e
  where not exists(select 1 from private.visits v join private.presence p on p.visit_id=v.id
   where v.id=(e->>'visit_id')::uuid and v.state='active' and not v.ghost
   and private.visible_domain(viewer,v.street_id,v.person_id))) then
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('person_id',p.person_id,'visit_id',v.id,'point',p.point,'received_at',p.received_at)),'[]')
  into pending from private.presence p join private.visits v on v.id=p.visit_id
  where v.street_id=street.id and v.state='active' and v.expires_at>t and not v.ghost and p.expires_at>t
   and private.visible_domain(viewer,v.street_id,v.person_id);
  while pg_catalog.jsonb_array_length(pending)>0 loop
   select a into seed from pg_catalog.jsonb_array_elements(pending) a
   order by (select count(*) from pg_catalog.jsonb_array_elements(pending) b
    where ((a->'point'->>'x')::float8-(b->'point'->>'x')::float8)^2+((a->'point'->>'y')::float8-(b->'point'->>'y')::float8)^2 <= (c->>'presence_radius_m')::float8^2) desc,
    (a->>'received_at')::timestamptz desc,(a->>'visit_id')::uuid limit 1;
   select pg_catalog.jsonb_agg(b) into batch from pg_catalog.jsonb_array_elements(pending) b
   where ((seed->'point'->>'x')::float8-(b->'point'->>'x')::float8)^2+((seed->'point'->>'y')::float8-(b->'point'->>'y')::float8)^2 <= (c->>'presence_radius_m')::float8^2;
   groups:=groups||pg_catalog.jsonb_build_array(batch);
   select coalesce(pg_catalog.jsonb_agg(b),'[]') into pending from pg_catalog.jsonb_array_elements(pending) b
   where not batch @> pg_catalog.jsonb_build_array(b);
  end loop;
  insert into private.presence_cache values(street.id,t,images,groups)
  on conflict(street_id) do update set built_at=excluded.built_at,image_state=excluded.image_state,groups=excluded.groups;
 else groups:=cached.groups;
 end if;
 for group_row in select g from pg_catalog.jsonb_array_elements(groups) g loop
  members:='[]'; points:='[]';
  for member_row in
   select e||pg_catalog.jsonb_build_object('expires_at',private.utc(p.expires_at))
   from pg_catalog.jsonb_array_elements(group_row) e join private.presence p on p.visit_id=(e->>'visit_id')::uuid
    join private.visits v on v.id=p.visit_id
   where p.expires_at>t and v.expires_at>t and v.state='active' and not v.ghost
    and private.visible_domain(viewer,v.street_id,v.person_id)
   order by pg_catalog.random()
  loop
   icon:=private.icon_result((member_row->>'person_id')::uuid);
   select d.icon_id into icon_id from private.daily_icons d where d.person_id=(member_row->>'person_id')::uuid and d.street_id=street.id;
   members:=members||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
    'icon_id',case when icon->>'today_path' is not null then icon_id end,
    'icon_path',icon->'today_path','icon_version',icon->'today_version','expires_at',member_row->'expires_at'));
   points:=points||pg_catalog.jsonb_build_array(member_row->'point');
  end loop;
  if pg_catalog.jsonb_array_length(members)>0 then
   answer:=answer||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('center',private.presence_center(points,street.area_xy),'members',members));
  end if;
 end loop;
 return pg_catalog.jsonb_build_object('count',total,'groups',answer);
end $$;

create or replace function private.presence_invalidate() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if tg_table_name='visits' then
  if old.state is distinct from new.state or old.ghost is distinct from new.ghost then
   delete from private.presence_cache where street_id=old.street_id;
  end if;
 elsif tg_table_name='street_icons' and old.published and not old.hidden
  and (not new.published or new.hidden or old.path is distinct from new.path) then
  delete from private.presence_cache where street_id=old.street_id;
 end if;
 return new;
end $$;
