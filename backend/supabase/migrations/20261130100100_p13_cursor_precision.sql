-- P-13: ミリ秒の応答からも同時刻の投稿を抜かさずページ送りする。
create or replace function private.chat_dispatch(viewer uuid,operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare target uuid; cursor_id uuid; cursor_time timestamptz; answer jsonb; c jsonb:=private.constants();
 ids uuid[]:='{}'; item jsonb; q text; purpose text; page_size int:=(c->>'chat_page_size')::int;
begin
 if operation='chat_delete' then
  target:=private.input_uuid(payload,'id');
  update private.messages set deleted_at=coalesce(deleted_at,pg_catalog.clock_timestamp())
  where id=target and author_id=viewer and kind='post' and private.visible_domain(viewer,street_id,author_id);
  if not found then perform private.fail('not_found'); end if;
  return '{"deleted":true}';
 elsif operation='chat_list' then
  if payload ? 'before' then
   item:=payload->'before';
   if pg_catalog.jsonb_typeof(item) is distinct from 'object' or not(item ?& array['created_at','id'])
    or exists(select 1 from pg_catalog.jsonb_object_keys(item) k where k not in ('created_at','id'))
    or pg_catalog.jsonb_typeof(item->'created_at') is distinct from 'string' then perform private.fail('invalid_input'); end if;
   cursor_id:=private.input_uuid(item,'id');
   begin
    cursor_time:=(item->>'created_at')::timestamptz;
    if not pg_catalog.isfinite(cursor_time) then perform private.fail('invalid_input'); end if;
   exception when invalid_datetime_format or datetime_field_overflow then perform private.fail('invalid_input'); end;
  end if;
  -- 契約の時刻はミリ秒。IDと返した時刻が一致する行の内部精度を復元する。
  if cursor_id is not null then
   select coalesce((select m.created_at from private.messages m where m.id=cursor_id
    and private.visible_domain(viewer,m.street_id,m.author_id)
    and private.utc(m.created_at)=private.utc(cursor_time)),cursor_time) into cursor_time;
  end if;
  select coalesce(pg_catalog.jsonb_agg(private.chat_json(viewer,x) order by x.created_at desc,x.id desc),'[]') into answer
  from (select m.* from private.messages m where private.chat_visible(viewer,m)
   and (cursor_id is null or (m.created_at,m.id)<(cursor_time,cursor_id))
   order by m.created_at desc,m.id desc limit page_size+1) x;
  return pg_catalog.jsonb_build_object('messages',case when pg_catalog.jsonb_array_length(answer)>page_size then answer-page_size else answer end,
   'has_more',pg_catalog.jsonb_array_length(answer)>page_size);
 elsif operation='chat_levels' then
  if pg_catalog.jsonb_typeof(payload->'author_ids') is distinct from 'array' then perform private.fail('invalid_input'); end if;
  if pg_catalog.jsonb_array_length(payload->'author_ids')>(c->>'chat_levels_limit')::int then perform private.fail('invalid_input'); end if;
  for item in select pg_catalog.jsonb_array_elements(payload->'author_ids') loop
   target:=private.input_uuid(pg_catalog.jsonb_build_object('id',item),'id');
   if not target=any(ids) then ids:=pg_catalog.array_append(ids,target); end if;
  end loop;
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',id,'level_since',private.utc(private.chat_level(id))) order by n),'[]') into answer
  from pg_catalog.unnest(ids) with ordinality a(id,n) where private.visible_domain(viewer,null,id) and not private.blocked(viewer,id);
  return pg_catalog.jsonb_build_object('levels',answer);
 else
  if pg_catalog.jsonb_typeof(payload->'query') is distinct from 'string' then perform private.fail('invalid_input'); end if;
  purpose:=coalesce(payload->>'for','mention');
  if payload ? 'for' and (pg_catalog.jsonb_typeof(payload->'for') is distinct from 'string' or purpose not in ('mention','block')) then perform private.fail('invalid_input'); end if;
  q:=private.name_trim(payload->>'query');
  if pg_catalog.left(q,1)='@' then q:=private.name_trim(pg_catalog.substr(q,2)); end if;
  if pg_catalog.char_length(q)>(c->>'name_max')::int then perform private.fail('invalid_input'); end if;
  q:=pg_catalog.lower(pg_catalog.normalize(q,'NFKC'));
  select coalesce(pg_catalog.jsonb_agg(private.pin_person(x.id) order by x.latest desc nulls last,x.name_normalized,x.id),'[]') into answer
  from (select p.id,p.name_normalized,recent.latest from private.profiles p
   left join lateral (select max(m.created_at) latest from private.messages m where m.author_id=p.id and m.kind='post' and m.deleted_at is null and m.created_at>pg_catalog.clock_timestamp()-pg_catalog.make_interval(hours=>(c->>'message_hours')::int) and private.visible_domain(viewer,m.street_id,m.author_id)) recent on true
   where p.id<>viewer and private.visible_domain(viewer,null,p.id) and private.account_access(p.id)->>'status'='active'
   and (not private.blocked(viewer,p.id) or (purpose='block' and exists(select 1 from private.blocks b where b.blocker_id=viewer and b.blocked_id=p.id)))
   and (case when q='' then recent.latest is not null else pg_catalog.starts_with(p.name_normalized,q) end)
   order by recent.latest desc nulls last,p.name_normalized,p.id limit (c->>'member_search_limit')::int) x;
  return pg_catalog.jsonb_build_object('people',answer);
 end if;
end $$;
