-- 公開範囲と公開時のステッカーを同じ版で読み取る。
create or replace function private.street_dispatch(person_id uuid, operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare street private.streets; s private.stickers; reason text; area jsonb; result jsonb; new_id uuid;
begin
 if operation='street_get' then
  select t.* into strict street from private.streets t join private.members m on m.review=t.review where m.id=person_id for share of t;
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('name',name,'lat',published_place->'lat','lon',published_place->'lon') order by id),'[]'::jsonb)
   into result from private.stickers where street_id=street.id and published_place is not null;
  return pg_catalog.jsonb_build_object('id',street.id,'name',street.name,'area_version',street.area_version,'area',street.area_lat_lon,'stickers',result,'my_visit_count',0);
 end if;
 perform private.operator_require(person_id);
 -- すべてのステッカー変更・公開を街の行で直列化。仮表示も同じスナップショットで作る。
 select * into strict street from private.streets where not review for update;
 if operation='op_stickers' then
  select coalesce(pg_catalog.jsonb_agg(private.sticker_row(x) order by x.created_at,x.id),'[]'::jsonb) into result from private.stickers x where street_id=street.id;
  return pg_catalog.jsonb_build_object('stickers',result,'area_version',street.area_version);
 end if;
 if operation<>'op_area_preview' then reason:=private.operator_reason(payload); end if;
 if operation in ('op_area_preview','op_area_publish') then
  area:=private.street_area(street.id,payload->'ids');
  if operation='op_area_preview' then return area-'xy'; end if;
  update private.streets set area_version=coalesce(area_version,0)+1,area_lat_lon=area->'area',area_xy=area->'xy' where id=street.id returning * into street;
  update private.stickers set published_place=null,state=case when state='published' then 'installed' else state end,
   updated_at=case when state='published' then pg_catalog.clock_timestamp() else updated_at end where street_id=street.id and published_place is not null;
  update private.stickers set state='published',published_place=place,updated_at=pg_catalog.clock_timestamp()
   where street_id=street.id and id in (select (v#>>'{}')::uuid from pg_catalog.jsonb_array_elements(payload->'ids') v);
  perform private.operator_record(person_id,operation,street.id,reason);
  return pg_catalog.jsonb_build_object('area_version',street.area_version,'area',street.area_lat_lon);
 end if;
 if pg_catalog.jsonb_typeof(payload->'id') is distinct from 'string' or payload->>'id' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then perform private.fail('invalid_input'); end if;
 select * into s from private.stickers where id=(payload->>'id')::uuid and street_id=street.id for update;
 if not found then perform private.fail('not_found'); end if;
 if operation='op_sticker_step' then
  if pg_catalog.jsonb_typeof(payload->'step') is distinct from 'string' or payload->>'step' not in ('verified_locked','installed')
   or s.state in ('suspended','replaced') or (s.state='registered' and payload->>'step'='installed') then perform private.fail('invalid_input'); end if;
  if s.state='registered' or (s.state='verified_locked' and payload->>'step'='installed') then
   update private.stickers set state=payload->>'step',updated_at=pg_catalog.clock_timestamp() where id=s.id returning * into s;
  end if;
 elsif operation='op_sticker_move' then
  if s.state in ('suspended','replaced') then perform private.fail('invalid_input'); end if;
  update private.stickers set place=private.sticker_place(payload->'place'),updated_at=pg_catalog.clock_timestamp() where id=s.id returning * into s;
 elsif operation='op_sticker_suspend' then
  if s.state='replaced' then perform private.fail('invalid_input'); end if;
  if s.state<>'suspended' then update private.stickers set state='suspended',updated_at=pg_catalog.clock_timestamp() where id=s.id returning * into s; end if;
 elsif operation='op_sticker_replace' then
  new_id:=s.replacement_id;
  if s.state<>'replaced' then
   new_id:=private.sticker_new(street.id,s.name,s.place);
   update private.stickers set state='replaced',replacement_id=new_id,updated_at=pg_catalog.clock_timestamp() where id=s.id;
  end if;
 end if;
 perform private.operator_record(person_id,operation,s.id,reason);
 if operation='op_sticker_replace' then return private.sticker_result(person_id,new_id); end if;
 return private.sticker_row(s);
end $$;
-- Supabase の既定権限を明示的に閉じる。
revoke all on function private.operator_require(uuid), private.operator_reason(jsonb),
 private.operator_record(uuid,text,uuid,text), private.street_projection(), private.geographic_projection(),
 private.sticker_place(jsonb), private.sticker_row(private.stickers), private.sticker_new(uuid,text,jsonb),
 private.sticker_result(uuid,uuid), private.sticker_execute(uuid,jsonb), private.street_area(uuid,jsonb),
 private.street_dispatch(uuid,text,jsonb) from public, anon, authenticated;
