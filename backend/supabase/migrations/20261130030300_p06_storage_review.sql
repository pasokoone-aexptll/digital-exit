-- 街の分けの比較に使うローカル変数名を列名と区別する。
create or replace function private.image_readable(bucket text, path text) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare uid uuid:=private.image_session(); viewer_review boolean;
begin
 if uid is null or private.account_access(uid)->>'status'<>'active' then return false; end if;
 select m.review into viewer_review from private.members m where m.id=uid;
 if bucket='avatars' then
  return exists(select 1 from private.profiles p join private.members m on m.id=p.id
   where (p.id=uid and p.avatar_upload_path=path) or
    (p.avatar_path=path and not p.avatar_hidden and m.review=viewer_review and m.suspended_at is null and m.withdrawn_at is null));
 elsif bucket='street-icons' then
  return exists(select 1 from private.street_icons i join private.members m on m.id=i.owner_id join private.streets s on s.id=i.street_id
   where i.path=image_readable.path and ((i.published and not i.hidden and m.review=viewer_review and s.review=viewer_review
    and m.suspended_at is null and m.withdrawn_at is null)
   or (i.owner_id=uid and not i.published and not i.hidden and i.retired_at is null
    and pg_catalog.now()<=i.created_at+pg_catalog.make_interval(secs=>(private.constants()->>'icon_upload_seconds')::int))));
 end if;
 return false;
end $$;
