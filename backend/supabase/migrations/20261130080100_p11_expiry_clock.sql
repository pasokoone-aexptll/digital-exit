-- ロック待ちで期限を越えた操作も、実際の確認時刻で止める。
create or replace function private.pin_visible(viewer uuid,p private.pins) returns boolean
language sql volatile security definer set search_path='' as $$
 select p.id is not null and p.deleted_at is null and p.expires_at>pg_catalog.clock_timestamp()
 and private.visible_domain(viewer,p.street_id,p.host_id) and not private.blocked(viewer,p.host_id);
$$;
-- 禁止語は実行時の表を読む。定数式として畳み込まない。
alter function private.pin_body(jsonb) volatile;
