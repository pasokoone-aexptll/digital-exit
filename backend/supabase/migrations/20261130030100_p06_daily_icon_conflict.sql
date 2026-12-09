-- PL/pgSQL の引数名と列名の衝突を避ける。
create or replace function private.icon_result(person_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare street uuid; today date; checked_at timestamptz:=pg_catalog.clock_timestamp();
 d private.daily_icons; i private.street_icons; contribution private.street_icons; choose boolean;
begin
 select s.id into strict street from private.streets s join private.members m on m.review=s.review where m.id=person_id;
 today := (checked_at at time zone 'Asia/Tokyo')::date;
 select * into d from private.daily_icons where daily_icons.person_id=icon_result.person_id and street_id=street for update;
 choose := not found or d.day<>today;
 if not choose and d.icon_id is not null then
  select * into i from private.street_icons where id=d.icon_id;
  -- 運営が止めた版は、その日は再抽選しない。
  if not i.hidden then
   choose := not i.published or exists(select 1 from private.members m where m.id=i.owner_id and (m.suspended_at is not null or m.withdrawn_at is not null));
  end if;
 end if;
 if choose then
  select x.* into i from private.street_icons x join private.members m on m.id=x.owner_id
   where x.street_id=street and x.owner_id<>person_id and x.published and not x.hidden
   and m.suspended_at is null and m.withdrawn_at is null order by pg_catalog.random() limit 1;
  insert into private.daily_icons values(person_id,street,today,i.id)
   on conflict on constraint daily_icons_pkey do update set day=excluded.day,icon_id=excluded.icon_id;
 end if;
 select * into contribution from private.street_icons x where x.owner_id=person_id and x.street_id=street
 and (x.published or x.hidden) and x.retired_at is null order by x.created_at desc limit 1;
 return pg_catalog.jsonb_build_object('contribution_path',case when not contribution.hidden then contribution.path end,
 'contribution_version',case when not contribution.hidden then private.utc(contribution.published_at) end,
 'today_path',case when not i.hidden then i.path end,'today_version',case when not i.hidden then private.utc(i.published_at) end,
 'next_shuffle_at',private.utc((today+1)::timestamp at time zone 'Asia/Tokyo'));
end $$;

