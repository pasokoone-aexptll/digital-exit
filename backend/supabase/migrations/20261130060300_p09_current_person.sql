-- P-09: SQL 関数の引数は、同名の person_id 列と区別する。
create or replace function private.visit_current(person_id uuid) returns private.visits
language sql stable security definer set search_path='' as $$
 select v.* from private.members m join private.visits v on v.id=m.latest_visit_id where m.id=$1;
$$;
