-- 相手の行がない場合も person 自体を JSON null にする。
create or replace function private.chat_json(viewer uuid,m private.messages) returns jsonb
language sql volatile security definer set search_path='' as $$
 select pg_catalog.jsonb_build_object('id',m.id,'kind',m.kind,'author',private.pin_person(m.author_id),
 'level_since',private.utc(private.chat_level(m.author_id)),'body',m.body,
 'mentions',coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('person',case when target.id is not null and target.withdrawn_at is null and target.suspended_at is null
 and private.visible_domain(viewer,null,target.id) and not private.blocked(viewer,target.id)
 then private.pin_person(target.id) else null end,
 'name_at_send',case when target.id is not null and target.withdrawn_at is null then x->'name_at_send' else null end) order by n)
 from pg_catalog.jsonb_array_elements(m.mentions) with ordinality a(x,n) left join private.members target on target.id=(x->>'id')::uuid),'[]'::jsonb),
 'mine',m.author_id=viewer,'created_at',private.utc(m.created_at));
$$;
