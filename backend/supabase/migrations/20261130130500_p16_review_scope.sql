-- 見本のループ変数と表の別名を分ける。
create or replace function private.review_refresh(content boolean) returns void
language plpgsql security definer set search_path='' as $$
declare s private.streets; r record; person uuid; v uuid; p uuid; center jsonb; point jsonb; ll jsonb;
 t timestamptz:=pg_catalog.clock_timestamp(); c jsonb:=private.constants(); dx numeric; grid numeric:=(c->>'presence_grid_m')::numeric;
begin
 select * into s from private.streets where review and area_xy is not null order by id limit 1 for update;
 if not found then return; end if;
 select pg_catalog.jsonb_build_object('x',avg((x->>'x')::numeric),'y',avg((x->>'y')::numeric)) into center from pg_catalog.jsonb_array_elements(s.area_xy) x;
 for r in select * from (values ('aoi','sample_aoi', (c->'review_offsets_m'->>0)::numeric),('ren','sample_ren',(c->'review_offsets_m'->>1)::numeric),('mio','sample_mio',(c->'review_offsets_m'->>2)::numeric)) q(slot,name,offset_m) loop
  select person_id into person from private.review_samples where slot=r.slot;
  if person is null then
   if not content then continue; end if;
   person:=pg_catalog.gen_random_uuid();
   insert into auth.users(id,created_at,updated_at) values(person,t,t);
   insert into private.members(id,review) values(person,true);
   insert into private.review_samples values(r.slot,person);
   insert into private.consents values(person,'18_plus',false,(select version from private.policy),t);
   insert into private.profiles(id,name,name_normalized,avatar_path,avatar_version) values(person,r.name,r.name,person||'/sample.jpg',t);
   insert into private.street_icons(owner_id,street_id,path,published,published_at) values(person,s.id,person||'/sample.jpg',true,t);
  end if;
  point:=pg_catalog.jsonb_build_object('x',pg_catalog.floor(((center->>'x')::numeric+r.offset_m)/grid)*grid+grid/2,'y',pg_catalog.floor((center->>'y')::numeric/grid)*grid+grid/2);
  -- 外なら決まった点へ寄せる。PIN の座標検査と同じ多角形を使う。
  ll:=private.presence_center(pg_catalog.jsonb_build_array(point),s.area_xy);
  if not exists(select 1 from pg_catalog.jsonb_array_elements(s.area_xy)) then return; end if;
  declare g extensions.geometry; vertices extensions.geometry[]; begin
   select pg_catalog.array_agg(extensions.st_makepoint((x->>'x')::float8,(x->>'y')::float8) order by n) into vertices from pg_catalog.jsonb_array_elements(s.area_xy) with ordinality a(x,n);
   g:=extensions.st_makepolygon(extensions.st_makeline(vertices||vertices[1]));
   if not extensions.st_covers(g,extensions.st_makepoint((point->>'x')::float8,(point->>'y')::float8)) then point:=center; end if;
  end;
  select id into v from private.visits where person_id=person and state='active';
  if v is null then
   insert into private.visits(person_id,street_id,writer_session,expires_at,ghost,mode_version)
   values(person,s.id,pg_catalog.gen_random_uuid(),t+pg_catalog.make_interval(secs=>(c->>'visit_seconds')::int),false,0) returning id into v;
   update private.members set latest_visit_id=v where id=person;
  else update private.visits set expires_at=t+pg_catalog.make_interval(secs=>(c->>'visit_seconds')::int) where id=v; end if;
  insert into private.presence values(person,v,point,t,t+pg_catalog.make_interval(secs=>(c->>'presence_seconds')::int))
  on conflict(person_id) do update set visit_id=excluded.visit_id,point=excluded.point,received_at=excluded.received_at,expires_at=excluded.expires_at;
  if content then
   update private.messages set deleted_at=coalesce(deleted_at,t) where author_id=person;
   delete from private.messages m where author_id=person and not private.report_retains('message',m.id);
   insert into private.messages(street_id,author_id,kind,body) values(s.id,person,'post',case r.slot when 'aoi' then 'こんばんは' when 'ren' then '公園のほう、人いますか？' else '3人くらいいます' end);
   if r.slot<>'ren' and not exists(select 1 from private.pins where host_id=person and deleted_at is null and expires_at>=t+pg_catalog.make_interval(secs=>(c->>'review_refresh_seconds')::int)) then
    delete from private.attendances where pin_id in(select id from private.pins where host_id=person);
    update private.pins set deleted_at=coalesce(deleted_at,t) where host_id=person;
    delete from private.pins p where host_id=person and not private.report_retains('pin',p.id);
    dx:=case when r.slot='mio' then (c->>'review_pin_offset_m')::numeric else 0 end;
    ll:=private.presence_center(pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('x',(center->>'x')::numeric+dx,'y',(center->>'y')::numeric)),s.area_xy);
    insert into private.pins(host_id,street_id,body,place,recruiting,capacity,expires_at)
    values(person,s.id,case r.slot when 'aoi' then '公園でボードゲームしてます。途中参加OK' else 'この辺り、今日は静か' end,ll,r.slot='aoi',case when r.slot='aoi' then (c->>'review_pin_capacity')::int end,t+pg_catalog.make_interval(hours=>(c->>'review_pin_hours')::int)) returning id into p;
    if r.slot='aoi' then
     -- ren は後のループで作られることがあるため、参加の追加は最後に行う。
     null;
    end if;
   end if;
  end if;
 end loop;
 if content then
  insert into private.attendances(pin_id,person_id,state)
  select sample_pin.id,rs.person_id,'arrived' from private.pins sample_pin join private.review_samples a on a.person_id=sample_pin.host_id and a.slot='aoi'
  cross join private.review_samples rs where rs.slot='ren' and sample_pin.deleted_at is null and sample_pin.expires_at>t on conflict(pin_id,person_id) do nothing;
 end if;
end $$;
