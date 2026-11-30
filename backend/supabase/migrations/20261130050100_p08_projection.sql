-- PostGIS の SRID 検索が search_path に依存しないよう、両方の投影を明示する。
create function private.geographic_projection() returns text
language sql immutable security definer set search_path='' as $$
 select '+proj=longlat +ellps=WGS84 +no_defs';
$$;
create or replace function private.street_area(street uuid, ids jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare selected uuid[]; hull extensions.geometry; ll extensions.geometry; xy jsonb; lat_lon jsonb;
begin
 if pg_catalog.jsonb_typeof(ids) is distinct from 'array' then perform private.fail('invalid_input'); end if;
 if exists(select 1 from pg_catalog.jsonb_array_elements(ids) v where pg_catalog.jsonb_typeof(v)<>'string' or v#>>'{}' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') then perform private.fail('invalid_input'); end if;
 select pg_catalog.array_agg(distinct (v#>>'{}')::uuid) into selected from pg_catalog.jsonb_array_elements(ids) v;
 if coalesce(pg_catalog.cardinality(selected),0)<(private.constants()->>'area_min_stickers')::int then perform private.fail('invalid_input'); end if;
 if (select count(*) from private.stickers where id=any(selected) and street_id=street and state in ('installed','published'))<>pg_catalog.cardinality(selected) then perform private.fail('invalid_input'); end if;
 begin
  select extensions.st_forcepolygonccw(extensions.st_convexhull(extensions.st_collect(
   extensions.st_transform(extensions.st_setsrid(extensions.st_makepoint((place->>'lon')::float8,(place->>'lat')::float8),4326),private.geographic_projection(),private.street_projection()))))
   into hull from private.stickers where id=any(selected) and street_id=street;
 exception when internal_error then perform private.fail('invalid_input'); end;
 if extensions.st_area(hull)<(private.constants()->>'area_min_square_meters')::float8 then perform private.fail('invalid_input'); end if;
 ll:=extensions.st_transform(hull,private.street_projection(),private.geographic_projection());
 select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('x',extensions.st_x(extensions.st_pointn(extensions.st_exteriorring(hull),n)),
 'y',extensions.st_y(extensions.st_pointn(extensions.st_exteriorring(hull),n))) order by n),
 pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('lat',extensions.st_y(extensions.st_pointn(extensions.st_exteriorring(ll),n)),
 'lon',extensions.st_x(extensions.st_pointn(extensions.st_exteriorring(ll),n))) order by n)
 into xy,lat_lon from pg_catalog.generate_series(1,extensions.st_npoints(hull)-1) n;
 return pg_catalog.jsonb_build_object('area',lat_lon,'xy',xy);
end $$;
